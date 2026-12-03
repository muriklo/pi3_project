import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../aplicacao/providers.dart';
import 'telas/ajustes.dart';
import 'telas/alerta.dart';
import 'telas/entrar.dart';
import 'telas/historico.dart';
import 'telas/inicio.dart';
import 'telas/nova_pulseira.dart';
import 'telas/papel.dart';
import 'telas/pulseira.dart';
import 'telas/saude.dart';

/// Mapa de telas: tres abas fixas embaixo (Inicio, Historico, Ajustes) e as
/// telas de detalhe abrindo por cima delas.
final roteadorProvider = Provider<GoRouter>((ref) {
  final mudou = ValueNotifier(0);
  ref.listen(sessaoProvider, (_, _) => mudou.value++);
  ref.listen(papelProvider, (_, _) => mudou.value++);
  ref.onDispose(mudou.dispose);

  return GoRouter(
    refreshListenable: mudou,
    redirect: (context, estado) {
      final local = estado.matchedLocation;
      // O alarme local abre mesmo sem sessao: ele nao depende da API.
      if (local.startsWith('/alarme/')) return null;
      if (ref.read(sessaoProvider) == null) return local == '/entrar' ? null : '/entrar';
      // Logo depois de entrar, a pessoa diz para que serve este celular.
      if (ref.read(papelProvider) == null) return local == '/papel' ? null : '/papel';
      if (local == '/entrar') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/entrar', builder: (_, _) => const EntrarTela()),
      GoRoute(path: '/papel', builder: (_, _) => const PapelTela()),
      GoRoute(
        path: '/alarme/:chave',
        builder: (_, e) => AlertaTela.local(chave: e.pathParameters['chave']!),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, navegacao) => EstruturaPrincipal(navegacao: navegacao),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => const InicioTela())]),
          StatefulShellBranch(routes: [GoRoute(path: '/historico', builder: (_, _) => const HistoricoTela())]),
          StatefulShellBranch(routes: [GoRoute(path: '/ajustes', builder: (_, _) => const AjustesTela())]),
        ],
      ),
      GoRoute(path: '/nova-pulseira', builder: (_, _) => const NovaPulseiraTela()),
      GoRoute(path: '/pulseira/:id', builder: (_, e) => PulseiraTela(id: e.pathParameters['id']!)),
      GoRoute(path: '/alerta/:id', builder: (_, e) => AlertaTela.servidor(id: e.pathParameters['id']!)),
      GoRoute(path: '/verificar', builder: (_, _) => const SaudeTela()),
    ],
  );
});

/// Barra de navegacao com rotulo em cada aba: icone sozinho nao explica.
class EstruturaPrincipal extends StatelessWidget {
  const EstruturaPrincipal({required this.navegacao, super.key});

  final StatefulNavigationShell navegacao;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: navegacao,
        bottomNavigationBar: NavigationBar(
          selectedIndex: navegacao.currentIndex,
          onDestinationSelected: (i) => navegacao.goBranch(i, initialLocation: i == navegacao.currentIndex),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Início'),
            NavigationDestination(icon: Icon(Icons.history), label: 'Histórico'),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ajustes',
            ),
          ],
        ),
      );
}
