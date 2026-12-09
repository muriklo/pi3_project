import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../aplicacao/providers.dart';
import '../../aplicacao/push.dart';
import '../../aplicacao/receptor.dart';
import '../../aplicacao/saude.dart';
import '../../dominio/modelos.dart';
import '../comum.dart';
import '../tema.dart';

/// Sem sinal por mais que isso, a pulseira esta longe (heartbeat a cada 10 s).
const _limiteSinal = Duration(seconds: 60);

/// Sem noticia no servidor por mais que isso, vale conferir o celular da
/// pessoa (a telemetria sobe a cada 5 min).
const _limiteServidor = Duration(minutes: 30);

class InicioTela extends ConsumerWidget {
  const InicioTela({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final papel = ref.watch(papelProvider);
    final pessoa = papel == PapelCelular.pessoa;
    final alarmes = ref.watch(receptorProvider.select((s) => s.alarmes));
    final pulseiras = ref.watch(pulseirasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SysCare'), actions: [EtiquetaPapel(papel)]),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(alertasProvider);
          ref.invalidate(_prontidaoProvider);
          ref.invalidate(pulseirasProvider);
          await ref.read(pulseirasProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            for (final alarme in alarmes.values) _CartaoAlarme(alarme),
            if (pessoa) const _StatusPessoa() else ...[const _StatusResponsavel(), const _AlertasAbertos()],
            TituloSecao(pessoa ? 'Pulseira' : 'Pessoas que você acompanha'),
            pulseiras.when(
              data: (lista) => lista.isEmpty
                  ? _SemPulseira(pessoa: pessoa)
                  : Column(children: [
                      for (final p in lista) pessoa ? _PulseiraPessoa(p) : _PulseiraResponsavel(p),
                    ]),
              loading: () => const Carregando(),
              error: (e, _) => ErroCarregar(erro: e, tentarDeNovo: () => ref.invalidate(pulseirasProvider)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => context.push('/nova-pulseira'),
              icon: const Icon(Icons.add),
              label: const Text('Adicionar pulseira'),
            ),
            if (pessoa) ...[const SizedBox(height: 16), const _Dica()],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------ celular da pessoa ----

class _StatusPessoa extends ConsumerWidget {
  const _StatusPessoa();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (varredura, motivo) = ref.watch(receptorProvider.select((s) => (s.varredura, s.motivo)));
    final vistas = ref.watch(receptorProvider.select((s) => s.vistas));
    final pulseiras = ref.watch(pulseirasProvider).value ?? const <Pulseira>[];
    final receptor = ref.read(receptorProvider.notifier);

    switch (varredura) {
      case EstadoVarredura.desligado:
        return CartaoStatus(
          nivel: NivelStatus.problema,
          icone: Icons.bluetooth_disabled,
          titulo: 'A escuta está desligada',
          texto: 'Se a pessoa cair, este celular não vai avisar ninguém.',
          rotuloAcao: 'Ligar a escuta',
          acao: receptor.ligar,
        );
      case EstadoVarredura.verificando:
        return const CartaoStatus(
          nivel: NivelStatus.neutro,
          icone: Icons.hourglass_top,
          titulo: 'Preparando a escuta',
          texto: 'Conferindo o Bluetooth e as permissões.',
        );
      case EstadoVarredura.suspenso || EstadoVarredura.aguardandoReinicio:
        return CartaoStatus(
          nivel: NivelStatus.problema,
          icone: Icons.warning_amber,
          titulo: 'Este celular não vai avisar ninguém',
          texto: motivo ?? 'A escuta parou.',
          rotuloAcao: 'Tentar de novo',
          acao: receptor.ligar,
          rotuloSecundaria: 'Ver o que falta',
          acaoSecundaria: () => context.push('/verificar'),
        );
      case EstadoVarredura.escutando:
        break;
    }

    return Relogio(builder: (context, agora) {
      if (pulseiras.isEmpty) {
        return const CartaoStatus(
          nivel: NivelStatus.neutro,
          icone: Icons.watch,
          titulo: 'Nenhuma pulseira cadastrada',
          texto: 'Adicione a pulseira com ela perto deste celular.',
        );
      }
      final nuncaOuvidas = [for (final p in pulseiras) if (vistas[p.bleId] == null) p];
      final longe = [
        for (final p in pulseiras)
          if (vistas[p.bleId] case final v? when agora.difference(v.em) > _limiteSinal) p,
      ];
      if (longe.isNotEmpty) {
        final p = longe.first;
        return CartaoStatus(
          nivel: NivelStatus.atencao,
          icone: Icons.sensors_off,
          titulo: 'Sem sinal da pulseira',
          texto: '${juntarNomes([for (final p in longe) p.titulo])}: último sinal '
              '${tempoDesde(vistas[p.bleId]!.em, agora)}. Aproxime este celular da pessoa.',
        );
      }
      if (nuncaOuvidas.isNotEmpty) {
        return CartaoStatus(
          nivel: NivelStatus.neutro,
          icone: Icons.sensors,
          titulo: 'Procurando a pulseira',
          texto: 'Aproxime este celular de ${juntarNomes([for (final p in nuncaOuvidas) p.titulo])}.',
        );
      }
      final unica = pulseiras.length == 1 ? pulseiras.single : null;
      return CartaoStatus(
        nivel: NivelStatus.ok,
        icone: Icons.sensors,
        titulo: 'Recebendo o sinal da pulseira',
        texto: unica != null
            ? '${unica.titulo} · último sinal ${tempoDesde(vistas[unica.bleId]!.em, agora)}'
            : 'As ${pulseiras.length} pulseiras estão por perto.',
      );
    });
  }
}

class _PulseiraPessoa extends ConsumerWidget {
  const _PulseiraPessoa(this.pulseira);

  final Pulseira pulseira;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visto = ref.watch(receptorProvider.select((s) => s.vistas[pulseira.bleId]));
    final dono = pulseira.ehDono(ref.watch(sessaoProvider)?.usuario.id ?? '');
    final bateria = visto?.anuncio.bateriaPct ?? pulseira.bateriaPct;
    return Card(
      child: Column(children: [
        ListTile(
          leading: AvatarPessoa(pulseira.titulo),
          title: Text(pulseira.titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Relogio(
            builder: (_, agora) => Text([
              if (bateria != null) 'Bateria $bateria%',
              visto == null ? 'Ainda sem sinal' : 'último sinal ${tempoDesde(visto.em, agora)}',
            ].join(' · ')),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/pulseira/${pulseira.id}'),
        ),
        if (dono) _QuemSeraAvisado(pulseira),
      ]),
    );
  }
}

/// Quem este celular avisa se a pulseira detectar uma queda.
class _QuemSeraAvisado extends ConsumerWidget {
  const _QuemSeraAvisado(this.pulseira);

  final Pulseira pulseira;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ativos = ref.watch(responsaveisProvider(pulseira.id)).value?.where((r) => r.ativo).toList();
    if (ativos == null) return const SizedBox.shrink();
    final estilos = Theme.of(context).textTheme;
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Divider(),
        if (ativos.isEmpty)
          Row(children: [
            Icon(Icons.warning_amber, color: cores.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Ninguém para avisar. Abra a pulseira e adicione um responsável.',
                  style: estilos.bodyMedium?.copyWith(color: cores.error)),
            ),
          ])
        else ...[
          Text('Se a pessoa cair, este celular avisa:', style: estilos.bodyMedium),
          const SizedBox(height: 4),
          for (final r in ativos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Icon(Icons.person, size: 20, color: cores.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(r.nome, style: estilos.bodyLarge)),
                Text(canaisDoResponsavel(r), style: estilos.bodyMedium?.copyWith(color: cores.onSurfaceVariant)),
              ]),
            ),
        ],
      ]),
    );
  }
}

class _Dica extends StatelessWidget {
  const _Dica();

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cores.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.info_outline, color: cores.onSurfaceVariant),
        const SizedBox(width: 10),
        const Expanded(
          child: Text('Deixe este celular perto da pessoa, com o Bluetooth ligado e carregando à noite.'),
        ),
      ]),
    );
  }
}

/// Queda ouvida por este celular: atalho para a tela com o andamento do envio.
class _CartaoAlarme extends StatelessWidget {
  const _CartaoAlarme(this.alarme);

  final AlarmeLocal alarme;

  @override
  Widget build(BuildContext context) {
    final destaque = !alarme.rebaixado && !alarme.cancelado;
    final cor = destaque ? Colors.white : null;
    final situacao = alarme.rebaixado
        ? 'Recusado pelo servidor'
        : alarme.cancelado
            ? 'Cancelado na pulseira · ${hora(alarme.recebidoEm)}'
            : alarme.simulado
            ? 'Simulação · ${hora(alarme.recebidoEm)}'
            : 'Avisando os responsáveis · ${hora(alarme.recebidoEm)}';
    return Card(
      color: destaque ? corEmergencia : null,
      child: ListTile(
        leading: Icon(iconeDoEvento(alarme.anuncio.evento.nomeApi), color: cor, size: 36),
        title: Text(
          rotulosEvento[alarme.anuncio.evento.nomeApi] ?? 'Emergência',
          style: TextStyle(color: cor, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(situacao, style: TextStyle(color: cor)),
        trailing: Icon(Icons.chevron_right, color: cor),
        onTap: () => context.push('/alarme/${alarme.chave}'),
      ),
    );
  }
}

// ------------------------------------------------- celular do responsavel ----

/// Notificacoes, Firebase e registro no servidor: o que precisa para o alerta chegar.
final _prontidaoProvider = FutureProvider.autoDispose<({bool notificacoes, bool push, bool registrado})>(
  (ref) async {
    ref.watch(papelProvider);
    return (
      notificacoes: await ref.read(alarmeProvider).notificacoesPermitidas(),
      push: ref.read(pushProvider).ativo,
      registrado: ref.read(preferenciasProvider).pushId != null,
    );
  },
);

class _StatusResponsavel extends ConsumerWidget {
  const _StatusResponsavel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(_prontidaoProvider).value;
    if (p == null) {
      return const CartaoStatus(
        nivel: NivelStatus.neutro,
        icone: Icons.hourglass_top,
        titulo: 'Conferindo este celular',
        texto: 'Só um instante.',
      );
    }
    if (!p.notificacoes) {
      return CartaoStatus(
        nivel: NivelStatus.problema,
        icone: Icons.notifications_off,
        titulo: 'Notificações bloqueadas',
        texto: 'Sem elas, o alarme não toca neste celular.',
        rotuloAcao: 'Permitir notificações',
        acao: () async {
          await ref.read(alarmeProvider).pedirNotificacoes();
          ref.invalidate(_prontidaoProvider);
        },
      );
    }
    if (!p.push) {
      return const CartaoStatus(
        nivel: NivelStatus.problema,
        icone: Icons.cloud_off,
        titulo: 'Este celular não recebe alertas',
        texto: 'O app foi gerado sem o Firebase ou o celular não tem o Google Play.',
      );
    }
    if (!p.registrado) {
      return CartaoStatus(
        nivel: NivelStatus.atencao,
        icone: Icons.sync_problem,
        titulo: 'Ainda não conectado',
        texto: 'Os alertas só chegam depois que este celular se registrar no servidor.',
        rotuloAcao: 'Tentar de novo',
        acao: () async {
          await executar(context, () => ref.read(registroPushProvider).registrar());
          ref.invalidate(_prontidaoProvider);
        },
      );
    }
    return const CartaoStatus(
      nivel: NivelStatus.ok,
      icone: Icons.notifications_active,
      titulo: 'Você vai receber os alertas',
      texto: 'Se a pessoa cair, este celular toca a sirene.',
    );
  }
}

/// Emergencias ainda sem desfecho, no topo, para ninguem precisar procurar.
class _AlertasAbertos extends ConsumerWidget {
  const _AlertasAbertos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(alertasProvider(null)).value ?? const <Alerta>[];
    final nomes = {for (final p in ref.watch(pulseirasProvider).value ?? const <Pulseira>[]) p.id: p.titulo};
    final abertos = [for (final a in lista) if (!a.encerrado && ehEmergencia(a.tipo)) a];
    final cores = Theme.of(context).colorScheme;
    return Column(children: [
      for (final a in abertos)
        Card(
          color: a.aberto ? corEmergencia : cores.tertiaryContainer,
          child: ListTile(
            leading: Icon(iconeDoEvento(a.tipo), size: 36, color: a.aberto ? Colors.white : null),
            title: Text(
              '${rotulosEvento[a.tipo] ?? 'Alerta'} · ${nomes[a.deviceId] ?? 'Pulseira'}',
              style: TextStyle(fontWeight: FontWeight.bold, color: a.aberto ? Colors.white : null),
            ),
            subtitle: Text(
              '${a.aberto ? 'Ninguém respondeu ainda' : 'Alguém está indo'} · ${hora(a.ocorridoEm)}',
              style: TextStyle(color: a.aberto ? Colors.white : null),
            ),
            trailing: Icon(Icons.chevron_right, color: a.aberto ? Colors.white : null),
            onTap: () => context.push('/alerta/${a.id}'),
          ),
        ),
    ]);
  }
}

class _PulseiraResponsavel extends StatelessWidget {
  const _PulseiraResponsavel(this.pulseira);

  final Pulseira pulseira;

  @override
  Widget build(BuildContext context) {
    final vistaEm = pulseira.vistaEm;
    final bateria = pulseira.bateriaPct;
    final cores = Theme.of(context).colorScheme;
    final recente = vistaEm != null && DateTime.now().difference(vistaEm) < _limiteServidor;
    final (icone, cor, texto) = vistaEm == null
        ? (Icons.help_outline, cores.onSurfaceVariant, 'Ainda sem notícias da pulseira')
        : recente
            ? (Icons.check_circle, cores.primary, 'Pulseira funcionando${bateria == null ? '' : ' · bateria $bateria%'}')
            : (
                Icons.warning_amber,
                coresStatus(context, NivelStatus.atencao).$2,
                'Sem notícias ${tempoDesde(vistaEm)}. Confira o celular da pessoa.',
              );
    return Card(
      child: ListTile(
        leading: AvatarPessoa(pulseira.titulo),
        title: Text(pulseira.titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icone, size: 18, color: cor)),
          const SizedBox(width: 6),
          Expanded(child: Text(texto)),
        ]),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/pulseira/${pulseira.id}'),
      ),
    );
  }
}

class _SemPulseira extends StatelessWidget {
  const _SemPulseira({required this.pessoa});

  final bool pessoa;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Text(
          pessoa
              ? 'Nenhuma pulseira ainda. Toque em "Adicionar pulseira" com a pulseira perto deste celular.'
              : 'Você ainda não acompanha ninguém. Passe o seu código (em Ajustes) para quem cadastrou '
                  'a pulseira, ou adicione uma pulseira.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      );
}
