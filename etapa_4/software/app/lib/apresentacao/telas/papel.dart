import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../aplicacao/providers.dart';
import '../../dominio/modelos.dart';
import '../comum.dart';

/// Escolha do papel deste celular, logo depois de entrar (ou em Ajustes).
class PapelTela extends ConsumerStatefulWidget {
  const PapelTela({super.key});

  @override
  ConsumerState<PapelTela> createState() => _PapelTelaState();
}

class _PapelTelaState extends ConsumerState<PapelTela> {
  late PapelCelular? _escolha = ref.read(papelProvider);
  bool _salvando = false;

  Future<void> _continuar() async {
    final escolha = _escolha;
    if (escolha == null) return;
    setState(() => _salvando = true);
    final ok = await executar(context, () => ref.read(papelProvider.notifier).definir(escolha));
    if (!mounted) return;
    setState(() => _salvando = false);
    if (!ok) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final estilos = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Este celular')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text('Como este celular vai ser usado?', style: estilos.headlineSmall),
            const SizedBox(height: 8),
            Text('Dá para trocar depois em Ajustes.', style: estilos.bodyLarge),
            const SizedBox(height: 16),
            _Opcao(
              icone: Icons.watch,
              titulo: 'Fica com quem usa a pulseira',
              texto: 'Recebe o sinal da pulseira e, se a pessoa cair, avisa os responsáveis. '
                  'Diz em voz alta que o alerta foi enviado e não recebe alertas.',
              selecionado: _escolha == PapelCelular.pessoa,
              aoTocar: () => setState(() => _escolha = PapelCelular.pessoa),
            ),
            _Opcao(
              icone: Icons.notifications_active,
              titulo: 'É de um responsável',
              texto: 'Recebe os alertas e toca a sirene quando a pessoa cair, mesmo de longe.',
              selecionado: _escolha == PapelCelular.responsavel,
              aoTocar: () => setState(() => _escolha = PapelCelular.responsavel),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _escolha == null || _salvando ? null : _continuar,
              child: _salvando
                  ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator())
                  : const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Opcao extends StatelessWidget {
  const _Opcao({
    required this.icone,
    required this.titulo,
    required this.texto,
    required this.selecionado,
    required this.aoTocar,
  });

  final IconData icone;
  final String titulo;
  final String texto;
  final bool selecionado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final estilos = Theme.of(context).textTheme;
    return Semantics(
      selected: selecionado,
      button: true,
      child: Card(
        color: selecionado ? cores.primaryContainer : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selecionado ? cores.primary : cores.outlineVariant,
            width: selecionado ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icone, size: 40, color: selecionado ? cores.onPrimaryContainer : cores.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: estilos.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(texto, style: estilos.bodyMedium),
                ]),
              ),
              const SizedBox(width: 8),
              Icon(
                selecionado ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selecionado ? cores.primary : cores.outline,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
