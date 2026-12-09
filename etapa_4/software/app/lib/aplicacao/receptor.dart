import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syscare_protocol/syscare_protocol.dart';
import 'package:universal_ble/universal_ble.dart' show AvailabilityState;

import '../dados/api.dart';
import '../dados/fila_envio.dart';
import '../dados/varredura_ble.dart';
import '../dominio/modelos.dart';
import 'envio.dart';
import 'providers.dart';
import 'sms_emergencia.dart';

/// Estados da Figura 3 da arquitetura.
enum EstadoVarredura { desligado, verificando, escutando, suspenso, aguardandoReinicio }

enum SituacaoEnvio { naFila, enviado, jaReportado, rejeitado, descartado, semConexao, sessaoExpirada, simulado }

/// SMS pelo plano do celular (Camada 3), enviado logo depois do alarme local.
/// `dispensado`: a pessoa cancelou na pulseira antes de o SMS sair.
enum SituacaoSms { aguardando, enviado, falhou, semPermissao, semContatos, indisponivel, dispensado }

/// Um alarme disparado por este celular a partir do radio.
class AlarmeLocal {
  const AlarmeLocal({
    required this.chave,
    required this.anuncio,
    required this.recebidoEm,
    this.alertaId,
    this.situacao = SituacaoEnvio.naFila,
    this.notificados,
    this.silenciado = false,
    this.detalhe,
    this.sms = SituacaoSms.aguardando,
    this.smsPara = const [],
    this.smsFalhas = const [],
    this.smsContatos = const [],
    this.cancelado = false,
    this.smsCancelamentoPara = const [],
    this.simulado = false,
  });

  final String chave;
  final Anuncio anuncio;
  final DateTime recebidoEm;

  /// Id do alerta na API, conhecido depois do primeiro envio aceito.
  final String? alertaId;
  final SituacaoEnvio situacao;
  final int? notificados;
  final bool silenciado;
  final String? detalhe;
  final SituacaoSms sms;

  /// Nomes de quem recebeu o SMS e de quem nao recebeu.
  final List<String> smsPara;
  final List<String> smsFalhas;

  /// Quem recebeu o SMS do alerta: o SMS de cancelamento vai para os mesmos.
  final List<ContatoSms> smsContatos;

  /// A API aceitou o cancelamento feito na pulseira: foi falso alarme.
  final bool cancelado;

  /// Quem recebeu o SMS de que o alerta foi cancelado.
  final List<String> smsCancelamentoPara;

  /// Disparado pelo botao "Simular queda": nao vai para a API.
  final bool simulado;

  /// A API respondeu que o anuncio nao e legitimo (Secao 4.7).
  bool get rebaixado => situacao == SituacaoEnvio.rejeitado;

  AlarmeLocal copiar({
    String? alertaId,
    SituacaoEnvio? situacao,
    int? notificados,
    bool? silenciado,
    String? detalhe,
    SituacaoSms? sms,
    List<String>? smsPara,
    List<String>? smsFalhas,
    List<ContatoSms>? smsContatos,
    bool? cancelado,
    List<String>? smsCancelamentoPara,
  }) =>
      AlarmeLocal(
        chave: chave,
        anuncio: anuncio,
        recebidoEm: recebidoEm,
        alertaId: alertaId ?? this.alertaId,
        situacao: situacao ?? this.situacao,
        notificados: notificados ?? this.notificados,
        silenciado: silenciado ?? this.silenciado,
        detalhe: detalhe ?? this.detalhe,
        sms: sms ?? this.sms,
        smsPara: smsPara ?? this.smsPara,
        smsFalhas: smsFalhas ?? this.smsFalhas,
        smsContatos: smsContatos ?? this.smsContatos,
        cancelado: cancelado ?? this.cancelado,
        smsCancelamentoPara: smsCancelamentoPara ?? this.smsCancelamentoPara,
        simulado: simulado,
      );
}

/// Ultimo anuncio ouvido de uma pulseira, de qualquer tipo.
class Visto {
  const Visto(this.anuncio, this.em, this.rssi);

  final Anuncio anuncio;
  final DateTime em;
  final int? rssi;
}

class EstadoReceptor {
  const EstadoReceptor({
    this.varredura = EstadoVarredura.desligado,
    this.motivo,
    this.vistas = const {},
    this.alarmes = const {},
  });

  final EstadoVarredura varredura;

  /// Por que esta suspenso ou aguardando reinicio.
  final String? motivo;
  final Map<String, Visto> vistas;
  final Map<String, AlarmeLocal> alarmes;

  EstadoReceptor comVarredura(EstadoVarredura v, [String? motivo]) =>
      EstadoReceptor(varredura: v, motivo: motivo, vistas: vistas, alarmes: alarmes);

  EstadoReceptor copiar({Map<String, Visto>? vistas, Map<String, AlarmeLocal>? alarmes}) =>
      EstadoReceptor(
        varredura: varredura,
        motivo: motivo,
        vistas: vistas ?? this.vistas,
        alarmes: alarmes ?? this.alarmes,
      );
}

/// Id de notificacao estavel entre execucoes do app, para silenciar depois.
int idNotificacao(String chave) {
  final [bleId, seq] = chave.split('-');
  return (int.parse(bleId, radix: 16) ^ (int.parse(seq) << 7)) & 0x7fffffff;
}

/// O celular receptor: escuta a pulseira, alarma e repassa a API.
class Receptor extends Notifier<EstadoReceptor> {
  late Deduplicador _dedup;
  Set<String> _daConta = {};
  StreamSubscription<Recepcao>? _recepcoes;
  StreamSubscription<AvailabilityState>? _bluetooth;
  Timer? _reinicio;
  int _falhas = 0;
  final Map<String, DateTime> _ultimaAtualizacao = {};

  @override
  EstadoReceptor build() {
    final prefs = ref.read(preferenciasProvider);
    _dedup = Deduplicador(prefs.dedup);
    _daConta = prefs.pulseirasDaConta;
    ref.listen(pulseirasProvider, (_, proximo) {
      final lista = proximo.value;
      if (lista == null) return;
      _daConta = {for (final p in lista) p.bleId};
      unawaited(atualizarContatos());
    });
    ref.onDispose(_liberar);
    return const EstadoReceptor();
  }

  VarreduraBle get _ble => ref.read(varreduraProvider);

  // ------------------------------------------------------- maquina ----
  Future<void> ligar() async {
    await ref.read(preferenciasProvider).salvarEscutar(true);
    // No Android 13+ as notificacoes comecam bloqueadas: sem elas, o aviso de
    // que a queda foi enviada nao aparece. Pedido aqui, no primeiro uso da
    // escuta (Secao 4.4).
    await ref.read(alarmeProvider).pedirNotificacoes();
    final sms = ref.read(smsCelularProvider);
    if (await sms.disponivel() && !await sms.temPermissao()) await sms.pedirPermissao();
    await _verificar();
  }

  Future<void> desligar() async {
    await ref.read(preferenciasProvider).salvarEscutar(false);
    await _liberar();
    try {
      await _ble.parar();
    } catch (_) {}
    state = state.comVarredura(EstadoVarredura.desligado);
  }

  Future<void> _verificar() async {
    _reinicio?.cancel();
    state = state.comVarredura(EstadoVarredura.verificando);
    try {
      if (!await _ble.temPermissoes()) await _ble.pedirPermissoes();
    } catch (_) {
      state = state.comVarredura(
          EstadoVarredura.suspenso, 'Permissão de Bluetooth ou de localização negada.');
      return;
    }
    _bluetooth ??= _ble.disponibilidade.listen(_aoMudarBluetooth);
    final bluetooth = await _ble.estado();
    if (bluetooth != AvailabilityState.poweredOn) {
      state = state.comVarredura(EstadoVarredura.suspenso, _motivoBluetooth(bluetooth));
      return;
    }
    _recepcoes ??= _ble.recepcoes.listen(_aoReceber);
    try {
      await _ble.iniciar();
      _falhas = 0;
      state = state.comVarredura(EstadoVarredura.escutando);
    } catch (e) {
      _agendarReinicio('A varredura falhou ao iniciar.');
    }
  }

  /// Reinicia so em mudanca de estado e com espera crescente (4, 8, 16... s):
  /// o Android 7+ ignora mais de 5 inicios de varredura em 30 s.
  void _agendarReinicio(String motivo) {
    _falhas++;
    final espera = Duration(seconds: min(60, 2 << _falhas));
    state = state.comVarredura(EstadoVarredura.aguardandoReinicio, motivo);
    _reinicio = Timer(espera, _verificar);
  }

  void _aoMudarBluetooth(AvailabilityState bluetooth) {
    final atual = state.varredura;
    if (atual == EstadoVarredura.desligado) return;
    if (bluetooth == AvailabilityState.poweredOn) {
      if (atual == EstadoVarredura.suspenso) unawaited(_verificar());
    } else if (atual != EstadoVarredura.suspenso) {
      state = state.comVarredura(EstadoVarredura.suspenso, _motivoBluetooth(bluetooth));
    }
  }

  static String _motivoBluetooth(AvailabilityState s) => switch (s) {
        AvailabilityState.poweredOff => 'O Bluetooth está desligado.',
        AvailabilityState.unauthorized => 'O app não tem permissão para usar o Bluetooth.',
        AvailabilityState.unsupported => 'Este celular não tem Bluetooth Low Energy.',
        _ => 'O Bluetooth não está disponível.',
      };

  Future<void> _liberar() async {
    _reinicio?.cancel();
    await _recepcoes?.cancel();
    _recepcoes = null;
    await _bluetooth?.cancel();
    _bluetooth = null;
  }

  // ------------------------------------------------ anuncio recebido ----
  void _aoReceber(Recepcao r) {
    final Anuncio anuncio;
    try {
      anuncio = Anuncio.decodificar(r.bytes);
    } on AnuncioInvalido {
      return; // outro dispositivo usando o Company ID de testes
    }
    _registrarVisto(anuncio, r);

    switch (decidir(anuncio, _dedup, _daConta)) {
      case Acao.ignorar:
        return;
      case Acao.telemetria:
        ref.read(agregadorProvider).registrar(anuncio, em: r.em, rssi: r.rssi);
        return;
      case Acao.alarmarEEnviar:
        // PRIMEIRO o aviso e o SMS: eles nao dependem de rede nem de GPS.
        _alarmar(anuncio, r);
      case Acao.notificarEEnviar:
        _avisar(anuncio);
      // Cancelamento: nada muda aqui antes de a API conferir a assinatura
      // (_aoCancelar, na volta do envio).
      case Acao.cancelarEEnviar:
      case Acao.apenasEnviar:
        break;
    }
    unawaited(ref.read(preferenciasProvider).salvarDedup(_dedup.estado));
    unawaited(_enfileirar(anuncio, r));
  }

  void _registrarVisto(Anuncio a, Recepcao r) {
    // O anuncio de emergencia chega a cada 100 ms: atualiza a tela 1x/s.
    final ultimo = _ultimaAtualizacao[a.bleId];
    if (ultimo != null && r.em.difference(ultimo) < const Duration(seconds: 1)) return;
    _ultimaAtualizacao[a.bleId] = r.em;
    state = state.copiar(vistas: {...state.vistas, a.bleId: Visto(a, r.em, r.rssi)});
  }

  String _quem(String bleId) {
    final lista = ref.read(pulseirasProvider).value ?? const <Pulseira>[];
    for (final p in lista) {
      if (p.bleId == bleId) return p.titulo;
    }
    return 'Pulseira $bleId';
  }

  /// Emergencia ouvida pelo radio, no celular da pessoa. Desde 09/12/2026 ele
  /// avisa em voz alta: dois tons curtos e a frase do evento ("Queda
  /// detectada. Enviando alerta aos seus contatos de emergencia..."), para a
  /// pessoa saber que pode cancelar no botao da pulseira. Toca uma vez e e
  /// diferente da sirene insistente, que continua so no celular do
  /// responsavel, pelo push.
  void _alarmar(Anuncio a, Recepcao r, {bool simulado = false}) {
    final chave = chaveDoEvento(a);
    unawaited(ref.read(alarmeProvider).avisoPessoa(
          evento: a.evento.nomeApi,
          id: idNotificacao(chave),
          titulo: '${simulado ? 'Simulação: ' : ''}${rotulosEvento[a.evento.nomeApi] ?? 'Emergência'}',
          texto: 'Avisando os responsáveis de ${_quem(a.bleId)}. '
              'Para cancelar, segure o botão da pulseira por 3 segundos.',
          payload: 'local:$chave',
        ));
    state = state.copiar(alarmes: {
      ...state.alarmes,
      chave: AlarmeLocal(
        chave: chave,
        anuncio: a,
        recebidoEm: r.em,
        simulado: simulado,
        situacao: simulado ? SituacaoEnvio.simulado : SituacaoEnvio.naFila,
      ),
    });
    // Camada 3: sai junto com o alarme, sem esperar a API nem a internet.
    unawaited(_enviarSms(a, r.em, teste: simulado));
  }

  void _atualizarAlarme(String chave, AlarmeLocal Function(AlarmeLocal) mudar) {
    final atual = state.alarmes[chave];
    if (atual != null) state = state.copiar(alarmes: {...state.alarmes, chave: mudar(atual)});
  }

  /// SMS a todos os responsaveis com telefone, pelo plano do celular.
  Future<void> _enviarSms(Anuncio a, DateTime quando, {required bool teste}) async {
    final chave = chaveDoEvento(a);
    final sms = ref.read(smsCelularProvider);
    if (!await sms.disponivel()) {
      return _atualizarAlarme(chave, (x) => x.copiar(sms: SituacaoSms.indisponivel));
    }
    if (!await sms.temPermissao()) {
      return _atualizarAlarme(chave, (x) => x.copiar(sms: SituacaoSms.semPermissao));
    }
    final contatos = ref.read(preferenciasProvider).contatosSms[a.bleId] ?? const [];
    if (contatos.isEmpty) {
      return _atualizarAlarme(chave, (x) => x.copiar(sms: SituacaoSms.semContatos));
    }
    // Espera o GPS ate 15 s: o SMS com o link do mapa vale a espera, e o
    // alerta ja foi para a fila de envio.
    final localizacao = ref.read(localizacaoProvider);
    final posicao = await localizacao.recente() ??
        await localizacao.atual().timeout(const Duration(seconds: 15), onTimeout: () => null);
    // Cancelado na pulseira enquanto o GPS respondia: o SMS nem sai.
    if (state.alarmes[chave]?.cancelado ?? false) {
      return _atualizarAlarme(chave, (x) => x.copiar(sms: SituacaoSms.dispensado));
    }
    final texto = textoSms(
      tipo: a.evento.nomeApi,
      quem: _quem(a.bleId),
      quando: quando,
      posicao: posicao,
      teste: teste,
    );
    final enviados = <ContatoSms>[];
    final falhas = <String>[];
    for (final c in contatos) {
      try {
        await sms.enviar(c.telefone, texto);
        enviados.add(c);
      } catch (_) {
        falhas.add(c.nome);
      }
    }
    _atualizarAlarme(chave, (x) => x.copiar(
          sms: enviados.isEmpty ? SituacaoSms.falhou : SituacaoSms.enviado,
          smsPara: [for (final c in enviados) c.nome],
          smsFalhas: falhas,
          smsContatos: enviados,
        ));
    // Cancelado enquanto os SMS saiam: _aoCancelar viu o SMS "aguardando" e
    // deixou o aviso de cancelamento para aqui.
    if (enviados.isNotEmpty && (state.alarmes[chave]?.cancelado ?? false)) {
      await _smsCancelamento(chave);
    }
  }

  /// SMS de que foi falso alarme, para quem recebeu o SMS do alerta.
  Future<void> _smsCancelamento(String chave) async {
    final alarme = state.alarmes[chave];
    if (alarme == null || alarme.smsContatos.isEmpty) return;
    final sms = ref.read(smsCelularProvider);
    final texto = textoSms(
      tipo: TipoEvento.cancelamento.nomeApi,
      quem: _quem(alarme.anuncio.bleId),
      quando: DateTime.now(),
      teste: alarme.simulado,
    );
    final para = <String>[];
    for (final c in alarme.smsContatos) {
      try {
        await sms.enviar(c.telefone, texto);
        para.add(c.nome);
      } catch (_) {
        // Sem sinal: quem nao recebeu ve o alerta como falso alarme no app.
      }
    }
    _atualizarAlarme(chave, (x) => x.copiar(smsCancelamentoPara: para));
  }

  /// Guarda no aparelho os telefones dos responsaveis das pulseiras de que o
  /// usuario e dono (so o dono ve a lista). Sem internet, vale o que ja estava.
  Future<void> atualizarContatos() async {
    final eu = ref.read(sessaoProvider)?.usuario.id;
    final inicial = ref.read(pulseirasProvider).value;
    if (eu == null || inicial == null) return;
    final prefs = ref.read(preferenciasProvider);
    final contatos = Map.of(prefs.contatosSms);
    for (final p in inicial) {
      if (!p.ehDono(eu)) continue;
      try {
        contatos[p.bleId] = destinatariosSms(await ref.read(apiProvider).responsaveis(p.id));
      } on ErroApi {
        // Mantem a lista anterior.
      }
    }
    // Pulseira excluida (ou que deixou de ser sua): os telefones de terceiros
    // saem do aparelho. Vale a lista mais nova, que pode ter mudado durante as
    // chamadas acima; sem lista carregada nada sai, para nao apagar tudo offline.
    final atual = ref.read(pulseirasProvider).value ?? inicial;
    contatos.removeWhere((bleId, _) => !atual.any((p) => p.bleId == bleId && p.ehDono(eu)));
    await prefs.salvarContatosSms(contatos);
  }

  /// Pulseira excluida: esquece o que este celular guardava dela. Sem isso, se
  /// ela for cadastrada de novo e o seq recomecar, as quedas seriam ignoradas
  /// como repeticao de um evento ja tratado.
  Future<void> esquecerPulseira(String bleId) async {
    _dedup = Deduplicador({..._dedup.estado}..remove(bleId));
    _daConta = {..._daConta}..remove(bleId);
    _ultimaAtualizacao.remove(bleId);
    state = state.copiar(vistas: {...state.vistas}..remove(bleId));
    await ref.read(preferenciasProvider).salvarDedup(_dedup.estado);
  }

  /// Demonstracao sem pulseira: aviso e SMS de verdade, marcados como teste,
  /// sem passar pela API (ela recusaria o anuncio sem a assinatura).
  void simularQueda(Pulseira pulseira) {
    final seq = Random().nextInt(0x10000);
    final anuncio = Anuncio.decodificar([
      versaoProtocolo,
      ...hexParaBytes(pulseira.bleId),
      TipoEvento.queda.codigo,
      seq & 0xFF,
      seq >> 8,
      pulseira.bateriaPct ?? 80,
      32,
      0, 0, 0, 0,
    ]);
    _alarmar(anuncio, Recepcao(bytes: anuncio.bytes, em: DateTime.now()), simulado: true);
  }

  void _avisar(Anuncio a) {
    unawaited(ref.read(alarmeProvider).aviso(
          id: idNotificacao(chaveDoEvento(a)),
          titulo: rotulosEvento[a.evento.nomeApi] ?? 'Aviso da pulseira',
          texto: '${_quem(a.bleId)} · bateria ${a.bateriaPct}%',
        ));
  }

  /// Grava na fila antes de enviar. Localizacao em dois tempos (Secao 5.4).
  Future<void> _enfileirar(Anuncio a, Recepcao r) async {
    final fila = ref.read(filaProvider);
    final localizacao = ref.read(localizacaoProvider);
    final rotinas = ref.read(rotinasProvider);
    final nome = ref.read(sessaoProvider)?.usuario.nome;
    final rotulo = nome == null ? 'Celular receptor' : 'Celular de $nome';

    final recente = await localizacao.recente();
    await fila.adicionar(ItemFila(
      anuncio: a,
      recebidoEm: r.em,
      rssi: r.rssi,
      posicao: recente,
      rotulo: rotulo,
      proximaEm: r.em,
    ));
    unawaited(rotinas.drenarFila());
    // O cancelamento nao precisa de posicao: o alerta ja tem a dele.
    if (recente != null || a.evento == TipoEvento.cancelamento) return;

    // Sem posicao recente: o alerta ja foi sem ela; a posicao vai num segundo
    // envio que a API funde ao primeiro (duplicado dentro de 180 s).
    final atual = await localizacao.atual();
    if (atual == null) return;
    await fila.adicionar(ItemFila(
      anuncio: a,
      recebidoEm: r.em,
      rssi: r.rssi,
      posicao: atual,
      rotulo: rotulo,
      proximaEm: DateTime.now(),
    ));
    unawaited(rotinas.drenarFila());
  }

  // -------------------------------------------------- volta da API ----
  void aoResultadoDoEnvio(ItemFila item, ResultadoItem r) {
    if (item.anuncio.evento == TipoEvento.cancelamento) return _aoCancelar(item, r);
    final atual = state.alarmes[item.chave];
    if (atual == null) return; // evento sem alarme: bateria, teste, pulseira alheia
    final novo = switch (r.desfecho) {
      Desfecho.enviado => atual.copiar(
          situacao: SituacaoEnvio.enviado,
          alertaId: r.envio!.alerta.id,
          notificados: r.envio!.notificados,
        ),
      // O segundo envio (com a posicao) volta como duplicado do proprio primeiro.
      Desfecho.duplicado => atual.copiar(
          situacao: atual.situacao == SituacaoEnvio.enviado
              ? SituacaoEnvio.enviado
              : SituacaoEnvio.jaReportado,
          alertaId: r.envio!.alerta.id,
        ),
      Desfecho.rejeitadoAssinatura ||
      Desfecho.retransmissao =>
        atual.copiar(situacao: SituacaoEnvio.rejeitado, detalhe: r.detalhe, silenciado: true),
      Desfecho.descartado => atual.copiar(situacao: SituacaoEnvio.descartado, detalhe: r.detalhe),
      Desfecho.sessaoExpirada => atual.copiar(situacao: SituacaoEnvio.sessaoExpirada),
      Desfecho.semConexao => atual.copiar(situacao: SituacaoEnvio.semConexao),
    };
    if (r.rebaixaAlarme) unawaited(ref.read(alarmeProvider).silenciar(idNotificacao(item.chave)));
    state = state.copiar(alarmes: {...state.alarmes, item.chave: novo});
  }

  /// Resposta da API ao cancelamento feito na pulseira. So aqui o aviso para
  /// e o SMS de cancelamento sai: o celular nao confere a assinatura, e um 0x06
  /// forjado nao pode calar uma queda de verdade (decisao de 09/12/2026). Sem
  /// internet, o cancelamento espera na fila e o alerta continua valendo.
  void _aoCancelar(ItemFila item, ResultadoItem r) {
    final aceito = r.desfecho == Desfecho.enviado || r.desfecho == Desfecho.duplicado;
    final cancelamento = item.anuncio;
    // Pulseira de outra conta: este celular so repassou.
    if (!aceito || !_daConta.contains(cancelamento.bleId)) return;
    final alerta = r.envio!.alerta;
    // O 0x06 de seq N cancela o alerta de seq N - 1.
    final chave = '${cancelamento.bleId}-${(cancelamento.seq - 1) & 0xFFFF}';
    // Um responsavel pode ter encerrado antes: o desfecho dele vale, e a API
    // nao avisou ninguem.
    final falsoAlarme = alerta.status == 'false_positive';
    final quem = _quem(cancelamento.bleId);
    final alarme = ref.read(alarmeProvider);
    unawaited(alarme.silenciar(idNotificacao(chave)));
    unawaited(alarme.aviso(
      id: idNotificacao(chaveDoEvento(cancelamento)),
      titulo: 'Alerta cancelado',
      texto: falsoAlarme
          ? '$quem: falso alarme, cancelado na pulseira. Os responsáveis foram avisados.'
          : '$quem: o alerta já tinha sido encerrado por um responsável.',
      payload: 'alerta:${alerta.id}',
    ));
    ref.invalidate(alertaProvider(alerta.id));
    ref.invalidate(alertasProvider);

    final atual = state.alarmes[chave];
    if (atual == null || atual.cancelado) return;
    _atualizarAlarme(chave, (x) => x.copiar(cancelado: falsoAlarme, silenciado: true, alertaId: alerta.id));
    if (falsoAlarme && atual.sms == SituacaoSms.enviado) unawaited(_smsCancelamento(chave));
  }

  // ------------------------------------------------- acoes da tela ----
  Future<void> silenciar(String chave) async {
    await ref.read(alarmeProvider).silenciar(idNotificacao(chave));
    final atual = state.alarmes[chave];
    if (atual != null) {
      state = state.copiar(alarmes: {...state.alarmes, chave: atual.copiar(silenciado: true)});
    }
  }

  Future<void> dispensar(String chave) async {
    await ref.read(alarmeProvider).silenciar(idNotificacao(chave));
    state = state.copiar(alarmes: {...state.alarmes}..remove(chave));
  }
}
