import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../aplicacao/providers.dart';
import '../../aplicacao/saude.dart';
import '../../dominio/modelos.dart';
import '../comum.dart';

/// Ajustes: papel do celular, verificacao, testes e conta, num lugar so.
class AjustesTela extends ConsumerWidget {
  const AjustesTela({super.key});

  static const _idAlarmeTeste = 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuario = ref.watch(sessaoProvider)?.usuario;
    final papel = ref.watch(papelProvider);
    if (usuario == null) return const Scaffold();
    final pessoa = papel == PapelCelular.pessoa;
    final cores = Theme.of(context).colorScheme;
    final estilos = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes'), actions: [EtiquetaPapel(papel)]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const TituloSecao('Este celular'),
          Card(
            child: Column(children: [
              ListTile(
                leading: Icon(pessoa ? Icons.watch : Icons.notifications_active, color: cores.primary),
                title: Text(pessoa ? 'Fica com quem usa a pulseira' : 'Celular de um responsável'),
                subtitle: Text(pessoa ? 'Recebe o sinal da pulseira e envia os alertas.' : 'Recebe os alertas.'),
                trailing: TextButton(onPressed: () => context.push('/papel'), child: const Text('Trocar')),
              ),
              const Divider(height: 1),
              const _ItemVerificar(),
            ]),
          ),
          const TituloSecao('Testar'),
          if (pessoa) ...[
            OutlinedButton.icon(
              onPressed: () => _simularQueda(context, ref),
              icon: const Icon(Icons.science),
              label: const Text('Simular uma queda'),
            ),
            _Explicacao('Mostra a tela de queda e manda um SMS de verdade, marcado como TESTE. '
                'Nada vai para o servidor.'),
          ] else ...[
            OutlinedButton.icon(
              onPressed: () => _testarAlarme(context, ref),
              icon: const Icon(Icons.campaign),
              label: const Text('Tocar alarme de teste'),
            ),
            _Explicacao('Confira se a sirene toca alto o bastante, mesmo no silencioso.'),
          ],
          const TituloSecao('Sua conta'),
          Card(
            child: Column(children: [
              ListTile(
                leading: AvatarPessoa(usuario.nome, raio: 20),
                title: Text(usuario.nome),
                subtitle: Text(usuario.email),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.badge),
                title: const Text('Seu código de responsável'),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Passe este código para quem cadastrou a pulseira, para você '
                      'receber os alertas dela.'),
                  const SizedBox(height: 4),
                  SelectableText(usuario.id, style: estilos.bodySmall?.copyWith(fontFamily: 'monospace')),
                ]),
                trailing: IconButton(
                  tooltip: 'Copiar código',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: usuario.id));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Código copiado')));
                  },
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              'Servidor: ${ref.watch(servidorProvider)}',
              style: estilos.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: cores.error),
            onPressed: () => _sair(context, ref, pessoa),
            icon: const Icon(Icons.logout),
            label: const Text('Sair da conta'),
          ),
        ],
      ),
    );
  }

  Future<void> _sair(BuildContext context, WidgetRef ref, bool pessoa) async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: Text(pessoa
            ? 'Este celular para de ouvir a pulseira e não vai mais avisar os responsáveis.'
            : 'Este celular para de receber os alertas.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sair')),
        ],
      ),
    );
    if (sair == true) await ref.read(sessaoProvider.notifier).sair();
  }

  /// Demonstracao sem a pulseira: tela de queda e SMS de verdade (marcado
  /// TESTE), sem passar pela API.
  Future<void> _simularQueda(BuildContext context, WidgetRef ref) async {
    final pulseiras = ref.read(pulseirasProvider).value ?? const <Pulseira>[];
    if (pulseiras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cadastre uma pulseira primeiro.')),
      );
      return;
    }
    final pulseira = pulseiras.length == 1
        ? pulseiras.single
        : await showDialog<Pulseira>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Simular queda de qual pulseira?'),
              children: [
                for (final p in pulseiras)
                  SimpleDialogOption(onPressed: () => Navigator.pop(context, p), child: Text(p.titulo)),
              ],
            ),
          );
    if (pulseira == null || !context.mounted) return;
    final contatos = ref.read(preferenciasProvider).contatosSms[pulseira.bleId] ?? const [];
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simular uma queda?'),
        content: Text(contatos.isEmpty
            ? 'Nenhum responsável com telefone: nenhum SMS será enviado.'
            : 'Um SMS DE VERDADE, marcado como TESTE, será enviado para '
                '${juntarNomes([for (final c in contatos) c.nome])}. O evento não vai para o servidor.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Simular')),
        ],
      ),
    );
    if (confirmou == true) ref.read(receptorProvider.notifier).simularQueda(pulseira);
  }

  Future<void> _testarAlarme(BuildContext context, WidgetRef ref) async {
    final alarme = ref.read(alarmeProvider);
    final mensageiro = ScaffoldMessenger.of(context);
    if (!await alarme.notificacoesPermitidas() && !await alarme.pedirNotificacoes()) {
      mensageiro.showSnackBar(const SnackBar(
        content: Text('Notificações bloqueadas: o alarme não pode tocar. Permita nas configurações.'),
      ));
      return;
    }
    await alarme.emergencia(
      id: _idAlarmeTeste,
      titulo: 'TESTE DO ALARME',
      texto: 'Confira se a sirene tocou alto o bastante.',
      payload: 'teste',
    );
    mensageiro.showSnackBar(SnackBar(
      duration: const Duration(seconds: 30),
      content: const Text('Alarme de teste tocando.'),
      action: SnackBarAction(label: 'Silenciar', onPressed: () => alarme.silenciar(_idAlarmeTeste)),
    ));
  }
}

class _Explicacao extends StatelessWidget {
  const _Explicacao(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Text(
          texto,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
}

/// Atalho para a verificacao, com o resumo dela na propria linha.
class _ItemVerificar extends ConsumerWidget {
  const _ItemVerificar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cores = Theme.of(context).colorScheme;
    final problemas = ref.watch(saudeProvider).value?.where((i) => i.ok == false).length;
    final (icone, cor, resumo) = switch (problemas) {
      null => (Icons.fact_check, cores.onSurfaceVariant, 'Verificando...'),
      0 => (Icons.check_circle, cores.primary, 'Tudo pronto'),
      1 => (Icons.error, cores.error, '1 item precisa de atenção'),
      final n => (Icons.error, cores.error, '$n itens precisam de atenção'),
    };
    return ListTile(
      leading: Icon(icone, color: cor),
      title: const Text('Verificar este celular'),
      subtitle: Text(resumo),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/verificar'),
    );
  }
}
