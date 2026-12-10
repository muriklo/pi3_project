import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syscare_app/aplicacao/providers.dart';
import 'package:syscare_app/apresentacao/comum.dart';
import 'package:syscare_app/apresentacao/telas/alerta.dart';
import 'package:syscare_app/dados/alarme.dart';
import 'package:syscare_app/dados/armazenamento.dart';
import 'package:syscare_app/dominio/modelos.dart';

import 'apoio.dart';

/// Alerta cancelado no botao da pulseira, como a API devolve (resposta real).
Alerta _cancelado() => Alerta.deJson(respostasApi['alerta_cancelado_na_pulseira'] as Map<String, dynamic>);

class _AlarmeMudo extends Alarme {
  @override
  Future<bool> tocando(int id) async => false;
}

void main() {
  test('o modelo reconhece o cancelamento pela pulseira', () {
    final a = _cancelado();
    expect(a.status, 'false_positive');
    expect(a.canceladoNaPulseira, isTrue);
    expect(a.encerradoEm, isNotNull);

    final aberto = Alerta.deJson(respostasApi['envio_alerta']['alert'] as Map<String, dynamic>);
    expect(aberto.canceladoNaPulseira, isFalse);
    expect(aberto.encerradoEm, isNull);
  });

  test('falso alarme encerrado por um responsavel nao e cancelamento da pulseira', () {
    final json = Map<String, dynamic>.of(respostasApi['alerta_cancelado_na_pulseira'] as Map<String, dynamic>)
      ..['notes'] = null;
    expect(Alerta.deJson(json).canceladoNaPulseira, isFalse);
  });

  testWidgets('o selo das listas diz que foi cancelado na pulseira', (tester) async {
    final json = Map<String, dynamic>.of(respostasApi['alerta_cancelado_na_pulseira'] as Map<String, dynamic>)
      ..['notes'] = null;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          SeloStatus.doAlerta(_cancelado()),
          SeloStatus.doAlerta(Alerta.deJson(json)),
        ]),
      ),
    ));
    expect(find.text('Cancelado na pulseira'), findsOneWidget);
    expect(find.text('Falso alarme'), findsOneWidget);
  });

  Future<void> abrir(WidgetTester tester, Future<Alerta> Function() buscar) async {
    SharedPreferences.setMockInitialValues({});
    final preferencias = await PreferenciasReceptor.abrir();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferenciasProvider.overrideWithValue(preferencias),
        alarmeProvider.overrideWithValue(_AlarmeMudo()),
        sessaoInicialProvider.overrideWithValue(const SessaoSalva(
          token: 'x',
          usuario: Usuario(id: 'u1', email: 'a@b.c', nome: 'Ana'),
        )),
        pulseirasProvider.overrideWith((ref) async => const <Pulseira>[]),
        alertaProvider.overrideWith((ref, id) => buscar()),
      ],
      child: const MaterialApp(home: AlertaTela.servidor(id: 'a1')),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('alerta aberto pelo historico que nao carrega mostra o erro, sem quebrar a tela', (tester) async {
    await abrir(tester, () async => throw Exception('sem rede'));
    expect(tester.takeException(), isNull);
    expect(find.byType(ErroCarregar), findsOneWidget);
  });

  testWidgets('a tela do alerta avisa o responsavel do cancelamento pela pulseira', (tester) async {
    await abrir(tester, () async => _cancelado());
    expect(tester.takeException(), isNull);

    // No cabecalho e no andamento.
    expect(find.text('Cancelado na pulseira'), findsOneWidget);
    expect(find.textContaining('a própria pessoa segurou o botão'), findsOneWidget);
    expect(find.text('Encerrado como falso alarme.'), findsNothing);
    // Encerrado: nada para o responsavel fazer.
    expect(find.text('Estou indo'), findsNothing);
    expect(find.text('Encerrar alerta'), findsNothing);
  });
}
