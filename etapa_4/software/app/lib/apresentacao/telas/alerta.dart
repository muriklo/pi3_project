import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../aplicacao/providers.dart';
import '../../aplicacao/push.dart';
import '../../aplicacao/receptor.dart';
import '../../dominio/modelos.dart';
import '../comum.dart';
import '../tema.dart';

/// Tela de alerta. Dois modos:
///  - local: a queda que o radio deste celular (o da pessoa) ouviu. Mostra o
///    andamento do envio; nao ha sirene neste celular.
///  - servidor: aberta pelo push ou pelo historico, no celular do responsavel.
/// Os botoes vem primeiro; o andamento, depois.
class AlertaTela extends ConsumerWidget {
  const AlertaTela.local({required String this.chave, super.key}) : id = null;

  const AlertaTela.servidor({required String this.id, super.key}) : chave = null;

  final String? chave;
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = chave == null ? null : ref.watch(receptorProvider.select((s) => s.alarmes[chave]));
    final alertaId = id ?? local?.alertaId;
    final remoto = alertaId == null ? null : ref.watch(alertaProvider(alertaId));
    final alerta = remoto?.value;
    final sirenePush = alertaId != null && (ref.watch(sirenePushProvider(alertaId)).value ?? false);

    // App reaberto pela notificacao depois de ter sido encerrado: o estado da
    // queda se perdeu com o processo, mas o envio continua na fila.
    if (chave != null && local == null) return _AlarmeOrfao(chave: chave!);

    // Aberto pelo historico ou pelo push: so ha o que vem do servidor.
    if (alerta == null && local == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Alerta')),
        body: remoto != null && remoto.hasError
            ? ErroCarregar(erro: remoto.error!, tentarDeNovo: () => ref.invalidate(alertaProvider(alertaId!)))
            : const Carregando(),
      );
    }

    final tipo = alerta?.tipo ?? local!.anuncio.evento.nomeApi;
    final emergenciaAtiva = ehEmergencia(tipo) &&
        !(local?.rebaixado ?? false) &&
        !(local?.cancelado ?? false) &&
        (alerta == null || !alerta.encerrado);
    final simulado = local?.simulado ?? false;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: emergenciaAtiva ? corEmergencia : null,
        foregroundColor: emergenciaAtiva ? Colors.white : null,
        title: Text(simulado ? 'Simulação' : 'Alerta'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (alertaId != null) ref.invalidate(alertaProvider(alertaId));
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _Cabecalho(tipo: tipo, local: local, alerta: alerta, destaque: emergenciaAtiva),
            const SizedBox(height: 16),
            ..._acoesPrincipais(context, ref, local, alerta, alertaId, sirenePush),
            const TituloSecao('O que já aconteceu'),
            if (local != null) ...[_envioLocal(local), _sms(local), if (local.cancelado) _cancelamento(local)],
            if (remoto != null && remoto.hasError && alerta == null)
              ErroCarregar(erro: remoto.error!, tentarDeNovo: () => ref.invalidate(alertaProvider(alertaId!))),
            if (alerta != null)
              _Andamento(alerta, mostrarEnvio: local == null, cancelamentoJaMostrado: local?.cancelado ?? false),
            if (alerta == null && remoto != null && remoto.isLoading) const Carregando(),
            const SizedBox(height: 16),
            ..._acoesFinais(context, ref, local, alerta, alertaId),
            if (alerta != null && alerta.entregas.isNotEmpty) _DetalhesEnvio(alerta),
          ],
        ),
      ),
    );
  }

  void _recarregar(WidgetRef ref, String? alertaId) {
    if (alertaId != null) ref.invalidate(alertaProvider(alertaId));
    ref.invalidate(alertasProvider);
  }

  /// A sirene que veio pelo push.
  Future<void> _silenciarPush(WidgetRef ref, String? alertaId) async {
    if (alertaId == null) return;
    await ref.read(alarmeProvider).silenciar(idDoAlerta(alertaId));
    ref.invalidate(sirenePushProvider(alertaId));
  }

  List<Widget> _acoesPrincipais(
    BuildContext context,
    WidgetRef ref,
    AlarmeLocal? local,
    Alerta? alerta,
    String? alertaId,
    bool sirenePush,
  ) {
    final api = ref.read(apiProvider);
    return [
      if (sirenePush) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: corEmergencia, foregroundColor: Colors.white),
          onPressed: () => _silenciarPush(ref, alertaId),
          icon: const Icon(Icons.volume_off),
          label: const Text('Silenciar sirene'),
        ),
        const SizedBox(height: 12),
      ],
      // "Estou indo" e de quem vai atender: nao aparece no celular da pessoa.
      if (local == null && alerta != null && alerta.aberto) ...[
        FilledButton.icon(
          onPressed: () => executar(context, () async {
            await api.confirmar(alerta.id);
            await _silenciarPush(ref, alertaId);
            _recarregar(ref, alertaId);
          }, sucesso: 'Os outros responsáveis foram avisados de que você está indo.'),
          icon: const Icon(Icons.directions_run),
          label: const Text('Estou indo'),
        ),
        const SizedBox(height: 12),
      ],
      if (alerta?.latitude != null && alerta?.longitude != null) ...[
        OutlinedButton.icon(
          onPressed: () => launchUrl(
            Uri.parse('https://www.google.com/maps/search/?api=1'
                '&query=${alerta!.latitude},${alerta.longitude}'),
            mode: LaunchMode.externalApplication,
          ),
          icon: const Icon(Icons.map),
          label: const Text('Ver no mapa'),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _acoesFinais(
    BuildContext context,
    WidgetRef ref,
    AlarmeLocal? local,
    Alerta? alerta,
    String? alertaId,
  ) {
    final receptor = ref.read(receptorProvider.notifier);
    return [
      if (alerta != null && !alerta.encerrado) ...[
        OutlinedButton.icon(
          onPressed: () async {
            final falsoAlarme = await _perguntarDesfecho(context);
            if (falsoAlarme == null || !context.mounted) return;
            final ok =
                await executar(context, () => ref.read(apiProvider).encerrar(alerta.id, falsoAlarme: falsoAlarme));
            if (!ok) return;
            if (local != null) await receptor.dispensar(local.chave);
            await _silenciarPush(ref, alertaId);
            _recarregar(ref, alertaId);
            if (context.mounted && local != null) _fechar(context);
          },
          icon: const Icon(Icons.task_alt),
          label: const Text('Encerrar alerta'),
        ),
        const SizedBox(height: 12),
      ],
      if (local != null &&
          (local.rebaixado || local.simulado || local.cancelado || (alerta?.encerrado ?? false))) ...[
        OutlinedButton(
          onPressed: () async {
            await receptor.dispensar(local.chave);
            if (context.mounted) _fechar(context);
          },
          child: const Text('Fechar'),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  /// true = falso alarme, false = atendido, null = cancelou.
  static Future<bool?> _perguntarDesfecho(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Como terminou?'),
          content: const Text('Isso ajuda a calibrar o detector de quedas.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Falso alarme')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Atendido'),
            ),
          ],
        ),
      );

  static Widget _envioLocal(AlarmeLocal local) {
    final n = local.notificados ?? 0;
    final (icone, texto, nivel) = switch (local.situacao) {
      SituacaoEnvio.naFila => (Icons.upload, 'Enviando o alerta ao servidor...', NivelStatus.neutro),
      SituacaoEnvio.enviado => (
          Icons.check_circle,
          n > 0
              ? 'Alerta enviado. O servidor mandou $n ${n == 1 ? 'aviso' : 'avisos'} aos responsáveis.'
              : 'Alerta enviado ao servidor.',
          NivelStatus.ok,
        ),
      SituacaoEnvio.jaReportado => (
          Icons.check_circle,
          'Outro celular já tinha avisado os responsáveis.',
          NivelStatus.ok,
        ),
      SituacaoEnvio.rejeitado => (
          Icons.gpp_bad,
          'O servidor recusou este sinal (assinatura inválida ou sinal repetido). '
              'Ninguém foi avisado pelo app.',
          NivelStatus.problema,
        ),
      SituacaoEnvio.descartado => (
          Icons.info,
          'O servidor não aceitou o evento: ${local.detalhe ?? 'motivo não informado'}.',
          NivelStatus.atencao,
        ),
      SituacaoEnvio.semConexao => (
          Icons.cloud_off,
          'Sem internet. O alerta fica guardado e vai assim que a conexão voltar.',
          NivelStatus.atencao,
        ),
      SituacaoEnvio.sessaoExpirada => (
          Icons.lock_clock,
          'Sessão vencida. Entre de novo na conta para o alerta ir ao servidor.',
          NivelStatus.problema,
        ),
      SituacaoEnvio.simulado => (Icons.science, 'Simulação: nada foi enviado ao servidor.', NivelStatus.neutro),
    };
    return PassoAndamento(icone: icone, texto: texto, nivel: nivel);
  }

  /// Camada 3: SMS enviado pelo plano deste celular.
  static Widget _sms(AlarmeLocal local) {
    final falhas = local.smsFalhas.isEmpty ? '' : ' Não saiu para ${juntarNomes(local.smsFalhas)}.';
    final (icone, texto, nivel) = switch (local.sms) {
      SituacaoSms.aguardando => (Icons.sms, 'Enviando SMS aos responsáveis...', NivelStatus.neutro),
      SituacaoSms.enviado => (
          Icons.mark_chat_read,
          'SMS enviado para ${juntarNomes(local.smsPara)}.$falhas',
          falhas.isEmpty ? NivelStatus.ok : NivelStatus.atencao,
        ),
      SituacaoSms.falhou => (
          Icons.sms_failed,
          'O SMS não saiu. Confira o sinal da operadora e o saldo do celular.',
          NivelStatus.problema,
        ),
      SituacaoSms.semPermissao => (
          Icons.sms_failed,
          'Sem permissão para enviar SMS. Veja em Ajustes, Verificar este celular.',
          NivelStatus.problema,
        ),
      SituacaoSms.semContatos => (
          Icons.contact_phone,
          'Nenhum responsável com telefone para receber SMS.',
          NivelStatus.atencao,
        ),
      SituacaoSms.indisponivel => (Icons.phonelink_erase, 'Este celular não envia SMS (sem chip).', NivelStatus.atencao),
      SituacaoSms.dispensado => (
          Icons.sms,
          'Cancelado antes de o SMS sair: ninguém recebeu SMS.',
          NivelStatus.neutro,
        ),
    };
    return PassoAndamento(icone: icone, texto: texto, nivel: nivel);
  }

  /// A pessoa segurou o botao da pulseira e a API aceitou o cancelamento.
  static Widget _cancelamento(AlarmeLocal local) {
    final sms = local.smsCancelamentoPara.isEmpty
        ? ''
        : ' SMS de cancelamento para ${juntarNomes(local.smsCancelamentoPara)}.';
    return PassoAndamento(
      icone: Icons.cancel,
      texto: 'Cancelado na pulseira: falso alarme. Os responsáveis foram avisados.$sms',
      nivel: NivelStatus.ok,
    );
  }

  static void _fechar(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }
}

class _Cabecalho extends ConsumerWidget {
  const _Cabecalho({required this.tipo, required this.destaque, this.local, this.alerta});

  final String tipo;
  final bool destaque;
  final AlarmeLocal? local;
  final Alerta? alerta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pulseiras = ref.watch(pulseirasProvider).value ?? const <Pulseira>[];
    Pulseira? pulseira;
    for (final p in pulseiras) {
      if (p.id == alerta?.deviceId || p.bleId == local?.anuncio.bleId) pulseira = p;
    }
    final quem = pulseira?.titulo ?? (local != null ? 'Pulseira ${local!.anuncio.bleId}' : 'Pulseira');
    final quando = alerta?.ocorridoEm ?? local!.recebidoEm;
    final impacto = alerta?.impactoG ?? local?.anuncio.impactoG;
    final bateria = alerta?.bateriaPct ?? local?.anuncio.bateriaPct;
    final estilos = Theme.of(context).textTheme;
    final cores = Theme.of(context).colorScheme;
    final cor = destaque ? Colors.white : cores.onSurface;
    final detalhes = [
      if (impacto != null && impacto > 0) 'Impacto de ${impacto.toStringAsFixed(1).replaceAll('.', ',')} g',
      if (bateria != null) 'Bateria da pulseira: $bateria%',
    ];
    return Card(
      color: destaque ? corEmergencia : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(iconeDoEvento(tipo), size: 48, color: destaque ? Colors.white : null),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                rotulosEvento[tipo] ?? 'Alerta',
                style: estilos.headlineSmall?.copyWith(color: cor, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text('$quem · às ${hora(quando)}', style: estilos.titleMedium?.copyWith(color: cor)),
              if ((local?.cancelado ?? false) || (alerta?.canceladoNaPulseira ?? false))
                Text('Cancelado na pulseira', style: estilos.bodyLarge?.copyWith(color: cor))
              else if (local != null && !local!.rebaixado && !(alerta?.encerrado ?? false))
                Text('Avisando os responsáveis', style: estilos.bodyLarge?.copyWith(color: cor)),
              for (final d in detalhes) Text(d, style: estilos.bodyMedium?.copyWith(color: cor)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// O que o servidor sabe: quem foi avisado, quem esta indo, como terminou.
class _Andamento extends ConsumerWidget {
  const _Andamento(this.alerta, {required this.mostrarEnvio, required this.cancelamentoJaMostrado});

  final Alerta alerta;

  /// No celular do responsavel, diz de onde o alerta veio. No da pessoa, o
  /// envio ja aparece nos passos locais.
  final bool mostrarEnvio;

  /// O celular da pessoa ja mostra o cancelamento que ele mesmo repassou.
  final bool cancelamentoJaMostrado;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eu = ref.watch(sessaoProvider)?.usuario.id;
    final confirmadoEm = alerta.confirmadoEm;
    return Column(children: [
      if (mostrarEnvio)
        PassoAndamento(
          icone: Icons.cloud_done,
          texto: alerta.gateway == null ? 'Alerta recebido pelo servidor.' : 'Alerta enviado por: ${alerta.gateway}.',
        ),
      if (confirmadoEm != null)
        PassoAndamento(
          icone: Icons.directions_run,
          texto: alerta.confirmadoPor == eu
              ? 'Você avisou que está indo (${hora(confirmadoEm)}).'
              : 'Um responsável está indo (${hora(confirmadoEm)}).',
        ),
      if (alerta.aberto)
        alerta.rodada > 0
            ? PassoAndamento(
                icone: Icons.schedule,
                texto: 'Ninguém respondeu ainda. Aviso repetido ${alerta.rodada} '
                    '${alerta.rodada == 1 ? 'vez' : 'vezes'}.',
                nivel: NivelStatus.atencao,
              )
            : const PassoAndamento(
                icone: Icons.schedule,
                texto: 'Esperando alguém responder "Estou indo".',
                nivel: NivelStatus.neutro,
              ),
      if (alerta.canceladoNaPulseira) ...[
        if (!cancelamentoJaMostrado)
          PassoAndamento(
            icone: Icons.cancel,
            texto: 'Cancelado na pulseira${alerta.encerradoEm == null ? '' : ' (${hora(alerta.encerradoEm!)})'}: '
                'a própria pessoa segurou o botão e avisou que foi um falso alarme.',
            nivel: NivelStatus.ok,
          ),
      ] else if (alerta.encerrado)
        PassoAndamento(
          icone: Icons.task_alt,
          texto: alerta.status == 'false_positive' ? 'Encerrado como falso alarme.' : 'Encerrado: a pessoa foi atendida.',
        ),
    ]);
  }
}

class _DetalhesEnvio extends StatelessWidget {
  const _DetalhesEnvio(this.alerta);

  final Alerta alerta;

  @override
  Widget build(BuildContext context) => Card(
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.info_outline),
          title: const Text('Detalhes do envio'),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in alerta.entregas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text('${e.canal} · ${e.status} · ${e.destino}'
                    '${e.tentativa > 1 ? ' · tentativa ${e.tentativa}' : ''}'),
              ),
          ],
        ),
      );
}

class _AlarmeOrfao extends ConsumerWidget {
  const _AlarmeOrfao({required this.chave});

  final String chave;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Alerta')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Esta queda foi ouvida antes de o app ser reaberto. O alerta continua na '
              'fila de envio; veja a situação no Histórico.'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              await ref.read(alarmeProvider).silenciar(idNotificacao(chave));
              if (context.mounted) AlertaTela._fechar(context);
            },
            child: const Text('Fechar'),
          ),
        ]),
      );
}
