import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../aplicacao/saude.dart';
import '../comum.dart';

/// "Verificar este celular": cada pre-condicao do papel vira um item que o
/// usuario consegue conferir e corrigir.
class SaudeTela extends ConsumerWidget {
  const SaudeTela({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itens = ref.watch(saudeProvider);
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verificar este celular')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(saudeProvider.future),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          ...itens.when(
            loading: () => const [Carregando()],
            error: (e, _) => [ErroCarregar(erro: e, tentarDeNovo: () => ref.invalidate(saudeProvider))],
            data: (lista) => [
              for (final item in lista)
                Card(
                  child: ListTile(
                    leading: Icon(
                      switch (item.ok) {
                        true => Icons.check_circle,
                        false => Icons.error,
                        null => Icons.help,
                      },
                      color: switch (item.ok) {
                        true => cores.primary,
                        false => cores.error,
                        null => cores.tertiary,
                      },
                      size: 32,
                    ),
                    title: Text(item.titulo),
                    subtitle: Text(item.detalhe),
                    trailing: item.acao == null
                        ? null
                        : TextButton(
                            onPressed: () async {
                              await executar(context, item.acao!);
                              ref.invalidate(saudeProvider);
                            },
                            child: Text(item.rotuloAcao ?? 'Corrigir'),
                          ),
                  ),
                ),
            ],
          ),
        ]),
      ),
    );
  }
}
