import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../aplicacao/providers.dart';
import '../../aplicacao/saude.dart';
import '../../dominio/modelos.dart';
import '../comum.dart';

/// Uma pagina so, sem abas: numeros, quem e avisado, ultimos alertas e, no
/// fim e fechado, o que e tecnico.
class PulseiraTela extends ConsumerWidget {
  const PulseiraTela({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(pulseirasProvider);
    final usuarioId = ref.watch(sessaoProvider)?.usuario.id ?? '';
    Pulseira? pulseira;
    for (final p in lista.value ?? const <Pulseira>[]) {
      if (p.id == id) pulseira = p;
    }
    if (pulseira == null) {
      return Scaffold(
        appBar: AppBar(),
        body: lista.isLoading ? const Carregando() : const Center(child: Text('Pulseira não encontrada.')),
      );
    }
    final p = pulseira;
    final dono = p.ehDono(usuarioId);
    return Scaffold(
      appBar: AppBar(
        title: Text(p.titulo),
        actions: [
          if (dono)
            IconButton(tooltip: 'Editar pulseira', icon: const Icon(Icons.edit), onPressed: () => _editar(context, ref, p)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(responsaveisProvider(p.id));
          ref.invalidate(alertasProvider(p.id));
          ref.invalidate(pulseirasProvider);
          await ref.read(pulseirasProvider.future);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _Numeros(p),
            const TituloSecao('Quem é avisado'),
            if (dono)
              _Responsaveis(p.id)
            else
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('Só quem cadastrou a pulseira vê e muda esta lista: ela tem o telefone '
                    'de outras pessoas.'),
              ),
            const TituloSecao('Últimos alertas'),
            _UltimosAlertas(p.id),
            const SizedBox(height: 16),
            _DetalhesTecnicos(p, dono: dono),
          ],
        ),
      ),
    );
  }

  Future<void> _editar(BuildContext context, WidgetRef ref, Pulseira pulseira) async {
    final nome = TextEditingController(text: pulseira.nome);
    final pessoa = TextEditingController(text: pulseira.nomeUsuario);
    final escolha = await showDialog<_Edicao>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Editar pulseira'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: pessoa,
            decoration: const InputDecoration(labelText: 'Quem usa a pulseira'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 12),
          TextField(controller: nome, decoration: const InputDecoration(labelText: 'Nome da pulseira')),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: () => Navigator.pop(context, _Edicao.excluir),
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Excluir pulseira'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, _Edicao.salvar), child: const Text('Salvar')),
        ],
      ),
    );
    if (!context.mounted) return;
    switch (escolha) {
      case _Edicao.salvar:
        await executar(context, () async {
          await ref
              .read(apiProvider)
              .editarPulseira(pulseira.id, nome: nome.text.trim(), nomeUsuario: pessoa.text.trim());
          ref.invalidate(pulseirasProvider);
        });
      case _Edicao.excluir:
        await _excluir(context, ref, pulseira);
      case null:
        return;
    }
  }

  /// Exclusao de verdade: some para todos os responsaveis e o historico vai
  /// junto. Por isso pede confirmacao e diz que nao tem volta.
  Future<void> _excluir(BuildContext context, WidgetRef ref, Pulseira pulseira) async {
    final cores = Theme.of(context).colorScheme;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir esta pulseira?'),
        content: Text('A pulseira de ${pulseira.titulo} sai da sua conta e da de todos os '
            'responsáveis, e o histórico de alertas dela é apagado. Não dá para desfazer.\n\n'
            'Para usar a pulseira de novo, cadastre-a outra vez e grave a chave nova no firmware.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: cores.error, foregroundColor: cores.onError),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmou != true || !context.mounted) return;
    final excluida = await executar(context, () async {
      await ref.read(apiProvider).excluirPulseira(pulseira.id);
      await ref.read(receptorProvider.notifier).esquecerPulseira(pulseira.bleId);
      ref.invalidate(pulseirasProvider);
    }, sucesso: 'Pulseira excluída.');
    if (excluida && context.mounted) context.go('/');
  }
}

enum _Edicao { salvar, excluir }

/// Bateria, ultimo sinal e quantos alertas: o que se quer saber de relance.
class _Numeros extends ConsumerWidget {
  const _Numeros(this.pulseira);

  final Pulseira pulseira;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // O que este celular ouviu agora vale mais que o ultimo dado do servidor.
    final visto = ref.watch(receptorProvider.select((s) => s.vistas[pulseira.bleId]));
    final alertas = ref.watch(alertasProvider(pulseira.id)).value;
    final bateria = visto?.anuncio.bateriaPct ?? pulseira.bateriaPct;
    final sinal = visto?.em ?? pulseira.vistaEm;
    return Relogio(
      builder: (_, agora) => Row(children: [
        Expanded(child: _Numero(rotulo: 'Bateria', valor: bateria == null ? '—' : '$bateria%')),
        const SizedBox(width: 8),
        Expanded(child: _Numero(rotulo: 'Último sinal', valor: sinal == null ? 'Nunca' : 'há ${tempoCurto(sinal, agora)}')),
        const SizedBox(width: 8),
        Expanded(child: _Numero(rotulo: 'Alertas', valor: alertas == null ? '—' : '${alertas.length}')),
      ]),
    );
  }
}

class _Numero extends StatelessWidget {
  const _Numero({required this.rotulo, required this.valor});

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final estilos = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: cores.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rotulo, style: estilos.bodyMedium?.copyWith(color: cores.onSurfaceVariant)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(valor, style: estilos.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class _Responsaveis extends ConsumerWidget {
  const _Responsaveis(this.pulseiraId);

  final String pulseiraId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final responsaveis = ref.watch(responsaveisProvider(pulseiraId));
    final api = ref.read(apiProvider);
    final cores = Theme.of(context).colorScheme;
    void recarregar() {
      ref.invalidate(responsaveisProvider(pulseiraId));
      // Telefones guardados no celular para o SMS sair mesmo sem internet.
      ref.read(receptorProvider.notifier).atualizarContatos();
    }

    return responsaveis.when(
      loading: () => const Carregando(),
      error: (e, _) => ErroCarregar(erro: e, tentarDeNovo: recarregar),
      data: (lista) {
        final ordenada = [...lista]..sort((a, b) => a.prioridade.compareTo(b.prioridade));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (ordenada.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                'Ninguém ainda. Sem responsável, uma queda não avisa ninguém.',
                style: TextStyle(color: cores.error),
              ),
            )
          else
            Card(
              child: Column(children: [
                for (final (i, r) in ordenada.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: AvatarPessoa(r.nome, raio: 20),
                    title: Text(r.ativo ? r.nome : '${r.nome} (pausado)'),
                    subtitle: Text([canaisDoResponsavel(r), if (r.telefone != null) r.telefone!].join(' · ')),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Opções',
                      onSelected: (opcao) => executar(context, () async {
                        if (opcao == 'remover') {
                          if (!await _confirmarRemocao(context, r.nome)) return;
                          await api.removerResponsavel(pulseiraId, r.id);
                        } else {
                          await api.editarResponsavel(pulseiraId, r.id, ativo: !r.ativo);
                        }
                        recarregar();
                      }),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'ativo', child: Text(r.ativo ? 'Pausar avisos' : 'Voltar a avisar')),
                        const PopupMenuItem(value: 'remover', child: Text('Remover')),
                      ],
                    ),
                  ),
                ],
              ]),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Text('Todos são avisados ao mesmo tempo.'),
          ),
          OutlinedButton.icon(
            onPressed: () => _adicionar(context, ref, proximaPrioridade: lista.length + 1),
            icon: const Icon(Icons.person_add),
            label: const Text('Adicionar responsável'),
          ),
        ]);
      },
    );
  }

  static Future<bool> _confirmarRemocao(BuildContext context, String nome) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Remover $nome?'),
          content: const Text('Essa pessoa deixa de ser avisada quando houver uma queda.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remover')),
          ],
        ),
      ) ??
      false;

  Future<void> _adicionar(BuildContext context, WidgetRef ref, {required int proximaPrioridade}) async {
    final nome = TextEditingController();
    final telefone = TextEditingController();
    final codigo = TextEditingController();
    final salvar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Novo responsável'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nome,
              decoration: const InputDecoration(labelText: 'Nome'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: telefone,
              decoration: const InputDecoration(labelText: 'Telefone (para o SMS)'),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: codigo,
              decoration: const InputDecoration(
                labelText: 'Código do app (opcional)',
                helperText: 'Fica em Ajustes, no app do responsável.\nSem ele, a pessoa só recebe SMS.',
                helperMaxLines: 2,
              ),
              autocorrect: false,
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Adicionar')),
        ],
      ),
    );
    if (salvar != true || !context.mounted) return;
    await executar(context, () async {
      await ref.read(apiProvider).adicionarResponsavel(
            pulseiraId,
            nome: nome.text.trim(),
            telefone: telefone.text.trim().isEmpty ? null : telefone.text.trim(),
            usuarioId: codigo.text.trim().isEmpty ? null : codigo.text.trim(),
            prioridade: proximaPrioridade.clamp(1, 10),
          );
      ref.invalidate(responsaveisProvider(pulseiraId));
      await ref.read(receptorProvider.notifier).atualizarContatos();
    });
  }
}

class _UltimosAlertas extends ConsumerWidget {
  const _UltimosAlertas(this.pulseiraId);

  final String pulseiraId;

  static const _quantos = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(alertasProvider(pulseiraId)).when(
        loading: () => const Carregando(),
        error: (e, _) => ErroCarregar(erro: e, tentarDeNovo: () => ref.invalidate(alertasProvider(pulseiraId))),
        data: (alertas) => alertas.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text('Nenhum alerta até agora.'),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Card(
                  child: Column(children: [
                    for (final (i, a) in alertas.take(_quantos).indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: Icon(iconeDoEvento(a.tipo)),
                        title: Text(rotulosEvento[a.tipo] ?? a.tipo),
                        subtitle: Text(dataHora(a.ocorridoEm)),
                        trailing: SeloStatus.doAlerta(a),
                        onTap: () => context.push('/alerta/${a.id}'),
                      ),
                    ],
                  ]),
                ),
                if (alertas.length > _quantos)
                  TextButton(onPressed: () => context.go('/historico'), child: const Text('Ver todos no Histórico')),
              ]),
      );
}

class _DetalhesTecnicos extends StatelessWidget {
  const _DetalhesTecnicos(this.pulseira, {required this.dono});

  final Pulseira pulseira;
  final bool dono;

  @override
  Widget build(BuildContext context) {
    final vistaEm = pulseira.vistaEm;
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.info_outline),
        title: const Text('Detalhes técnicos'),
        children: [
          ListTile(title: const Text('Identificador da pulseira'), subtitle: SelectableText(pulseira.bleId)),
          ListTile(title: const Text('Nome da pulseira'), subtitle: Text(pulseira.nome)),
          ListTile(
            title: const Text('Seu papel nesta pulseira'),
            subtitle: Text(dono ? 'Dono: cadastrou a pulseira' : 'Responsável: vê e atende os alertas'),
          ),
          ListTile(
            title: const Text('Última comunicação com o servidor'),
            subtitle: Text(vistaEm == null ? 'Nunca' : '${dataHora(vistaEm)} (${tempoDesde(vistaEm)})'),
          ),
        ],
      ),
    );
  }
}
