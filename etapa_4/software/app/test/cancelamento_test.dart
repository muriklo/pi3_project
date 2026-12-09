import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syscare_app/aplicacao/providers.dart';
import 'package:syscare_app/aplicacao/receptor.dart';
import 'package:syscare_app/dados/alarme.dart';
import 'package:syscare_app/dados/api.dart';
import 'package:syscare_app/dados/armazenamento.dart';
import 'package:syscare_app/dados/fila_envio.dart';
import 'package:syscare_app/dados/localizacao.dart';
import 'package:syscare_app/dados/sms_celular.dart';
import 'package:syscare_app/dominio/modelos.dart';
import 'package:syscare_protocol/syscare_protocol.dart';
import 'package:universal_ble/universal_ble.dart';

import 'apoio.dart';

/// Vetores do plano do cancelamento: queda seq 1001 e o cancelamento dela.
final queda = hexParaBytes('01a1b2c3d401e903579615adadfd');
final cancelamento = hexParaBytes('01a1b2c3d406ea0357003b4a17e5');
const bleId = 'a1b2c3d4';
const chaveDaQueda = '$bleId-1001';

class _Radio extends UniversalBlePlatform {
  void ouvir(List<int> payload) => updateScanResult(BleDevice(
        deviceId: 'C0:FF:EE:00:00:01',
        name: null,
        rssi: -60,
        manufacturerDataList: [ManufacturerData(companyId, Uint8List.fromList(payload))],
      ));

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async => AvailabilityState.poweredOn;

  @override
  Future<void> startScan({ScanFilter? scanFilter, PlatformConfig? platformConfig}) async {}

  @override
  Future<void> stopScan() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('$invocation');
}

class _Alarme extends Alarme {
  final chamadas = <String>[];

  @override
  Future<bool> pedirNotificacoes() async => true;

  @override
  Future<void> avisoPessoa({
    required String evento,
    required int id,
    required String titulo,
    required String texto,
    required String payload,
  }) async =>
      chamadas.add('avisoPessoa $evento $id');

  @override
  Future<void> aviso({required int id, required String titulo, required String texto, String? payload}) async =>
      chamadas.add('aviso $titulo');

  @override
  Future<void> silenciar(int id) async => chamadas.add('silenciar $id');
}

class _Sms extends SmsCelular {
  final enviados = <String>[];

  @override
  Future<bool> disponivel() async => true;

  @override
  Future<bool> temPermissao() async => true;

  @override
  Future<void> enviar(String numero, String texto) async => enviados.add('$numero $texto');
}

class _SemGps extends Localizacao {
  @override
  Future<Posicao?> recente({Duration idadeMaxima = const Duration(minutes: 2)}) async => null;

  @override
  Future<Posicao?> atual() async => null;
}

/// A API: responde a queda com o alerta aberto e o cancelamento com o mesmo
/// alerta como falso alarme, ou recusa a assinatura do cancelamento.
class _Api extends ApiSysCare {
  _Api({this.recusaCancelamento = false})
      : super(urlBase: 'http://teste', token: () async => 'x', aoExpirarSessao: () {});

  final bool recusaCancelamento;
  final recebidos = <String>[];

  @override
  Future<ResultadoEnvio> enviarAlerta(ItemFila item) async {
    final evento = item.anuncio.evento;
    recebidos.add('${evento.nomeApi} ${item.anuncio.seq}');
    if (evento == TipoEvento.cancelamento && recusaCancelamento) {
      throw const ErroApi(401, 'Assinatura da pulseira invalida.');
    }
    final j = jsonDecode(jsonEncode(respostasApi['envio_alerta'])) as Map<String, dynamic>;
    final alerta = j['alert'] as Map<String, dynamic>;
    alerta['id'] = 'alerta-1001';
    alerta['seq'] = 1001;
    if (evento == TipoEvento.cancelamento) alerta['status'] = 'false_positive';
    return ResultadoEnvio.deJson(j);
  }

  @override
  Future<List<Responsavel>> responsaveis(String pulseiraId) async => throw const ErroApi(null, 'offline');
}

void main() {
  late _Radio radio;
  late _Alarme alarme;
  late _Sms sms;
  late PreferenciasReceptor preferencias;

  setUp(() async {
    radio = _Radio();
    UniversalBle.setInstance(radio);
    alarme = _Alarme();
    sms = _Sms();
    SharedPreferences.setMockInitialValues({});
    preferencias = await PreferenciasReceptor.abrir();
    await preferencias.salvarPapel(PapelCelular.pessoa);
    await preferencias.salvarContatosSms({
      bleId: [const ContatoSms(nome: 'Joana', telefone: '48999990000')],
    });
  });

  Future<ProviderContainer> abrir(WidgetTester tester, _Api api) async {
    const tela = SizedBox();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferenciasProvider.overrideWithValue(preferencias),
        alarmeProvider.overrideWithValue(alarme),
        smsCelularProvider.overrideWithValue(sms),
        localizacaoProvider.overrideWithValue(_SemGps()),
        filaProvider.overrideWithValue(FilaMemoria()),
        apiProvider.overrideWithValue(api),
        sessaoInicialProvider.overrideWithValue(const SessaoSalva(
          token: 'x',
          usuario: Usuario(id: 'u1', email: 'a@b.c', nome: 'Ana'),
        )),
        pulseirasProvider.overrideWith((ref) async => const [
              Pulseira(id: 'p1', bleId: bleId, nome: 'Pulseira do Sr. Jose', ownerId: 'u1', ativa: true),
            ]),
      ],
      child: const MaterialApp(home: tela),
    ));
    final container = ProviderScope.containerOf(tester.element(find.byWidget(tela)));
    await tester.runAsync(() => container.read(receptorProvider.notifier).ligar());
    await tester.pump();
    return container;
  }

  /// O anuncio chega, vai para a fila e a fila vai para a API.
  Future<void> ouvir(WidgetTester tester, List<int> payload) async {
    radio.ouvir(payload);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
  }

  testWidgets('queda: aviso falado e SMS; cancelamento aceito: silencia e avisa os contatos', (tester) async {
    final api = _Api();
    final container = await abrir(tester, api);

    await ouvir(tester, queda);
    final idDaQueda = idNotificacao(chaveDaQueda);
    expect(alarme.chamadas, ['avisoPessoa fall $idDaQueda']);
    expect(sms.enviados.single, startsWith('48999990000 SysCare: QUEDA DETECTADA'));
    expect(container.read(receptorProvider).alarmes[chaveDaQueda]!.situacao, SituacaoEnvio.enviado);

    await ouvir(tester, cancelamento);
    // O 0x06 fica 30 s no ar: a repeticao nao vai de novo para a API.
    await ouvir(tester, cancelamento);
    expect(api.recebidos, ['fall 1001', 'cancel 1002']);
    expect(alarme.chamadas.skip(1), ['silenciar $idDaQueda', 'aviso Alerta cancelado']);
    final alarmeLocal = container.read(receptorProvider).alarmes[chaveDaQueda]!;
    expect(alarmeLocal.cancelado, isTrue);
    expect(alarmeLocal.smsCancelamentoPara, ['Joana']);
    expect(sms.enviados.last, startsWith('48999990000 SysCare: ALERTA CANCELADO NA PULSEIRA'));
  });

  testWidgets('cancelamento recusado pela API: a queda continua valendo', (tester) async {
    final api = _Api(recusaCancelamento: true);
    final container = await abrir(tester, api);

    await ouvir(tester, queda);
    await ouvir(tester, cancelamento);

    expect(api.recebidos, ['fall 1001', 'cancel 1002']);
    expect(alarme.chamadas, ['avisoPessoa fall ${idNotificacao(chaveDaQueda)}']);
    expect(container.read(receptorProvider).alarmes[chaveDaQueda]!.cancelado, isFalse);
    expect(sms.enviados, hasLength(1));
  });
}
