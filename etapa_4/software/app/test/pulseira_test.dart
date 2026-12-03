import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syscare_app/aplicacao/providers.dart';
import 'package:syscare_app/apresentacao/telas/pulseira.dart';
import 'package:syscare_app/dados/alarme.dart';
import 'package:syscare_app/dados/api.dart';
import 'package:syscare_app/dados/armazenamento.dart';
import 'package:syscare_app/dados/sms_celular.dart';
import 'package:syscare_app/dominio/modelos.dart';

/// API falsa: anota cada chamada e, no DELETE, tira a pulseira da lista.
class _ApiFalsa implements HttpClientAdapter {
  _ApiFalsa(this.pulseiras);

  final List<Pulseira> pulseiras;
  final List<String> chamadas = [];

  @override
  Future<ResponseBody> fetch(RequestOptions opcoes, Stream<Uint8List>? _, Future<void>? _) async {
    chamadas.add('${opcoes.method} ${opcoes.path}');
    if (opcoes.method == 'DELETE') {
      pulseiras.removeWhere((p) => opcoes.path == '/v1/devices/${p.id}');
      return ResponseBody.fromString('', 204);
    }
    // Responsaveis e alertas da pulseira: listas vazias bastam para a tela.
    return ResponseBody.fromString(jsonEncode([]), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _AlarmeMudo extends Alarme {
  @override
  Future<bool> pedirNotificacoes() async => true;
}

class _SemSms extends SmsCelular {
  @override
  Future<bool> disponivel() async => false;
}

const _pulseira = Pulseira(
  id: 'p1',
  bleId: '01020304',
  nome: 'Pulseira de teste',
  nomeUsuario: 'Sr. João',
  ownerId: 'u1',
  ativa: true,
);

void main() {
  late PreferenciasReceptor preferencias;
  late _ApiFalsa api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferencias = await PreferenciasReceptor.abrir();
    // O que o celular guardava da pulseira e de outra que nao sera excluida.
    await preferencias.salvarDedup({'01020304': 1003, 'aabbccdd': 7});
    await preferencias.salvarContatosSms({
      '01020304': [const ContatoSms(nome: 'Paula', telefone: '+5548999990000')],
    });
    api = _ApiFalsa([_pulseira]);
  });

  Future<void> abrir(WidgetTester tester) async {
    final rotas = GoRouter(initialLocation: '/pulseira/p1', routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('Tela inicial'))),
      GoRoute(path: '/pulseira/:id', builder: (_, e) => PulseiraTela(id: e.pathParameters['id']!)),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferenciasProvider.overrideWithValue(preferencias),
        alarmeProvider.overrideWithValue(_AlarmeMudo()),
        smsCelularProvider.overrideWithValue(_SemSms()),
        sessaoInicialProvider.overrideWithValue(const SessaoSalva(
          token: 'x',
          usuario: Usuario(id: 'u1', email: 'a@b.c', nome: 'Ana'),
        )),
        pulseirasProvider.overrideWith((ref) async => List.of(api.pulseiras)),
        apiProvider.overrideWithValue(ApiSysCare(
          urlBase: 'http://api',
          token: () async => 'x',
          aoExpirarSessao: () {},
          dio: Dio(BaseOptions(baseUrl: 'http://api'))..httpClientAdapter = api,
        )),
      ],
      child: MaterialApp.router(routerConfig: rotas),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> pedirExclusao(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Editar pulseira'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir pulseira'));
    await tester.pumpAndSettle();
    expect(find.text('Excluir esta pulseira?'), findsOneWidget);
  }

  testWidgets('o dono exclui a pulseira pela edicao e o celular esquece dela', (tester) async {
    await abrir(tester);
    expect(find.text('Sr. João'), findsOneWidget);

    await pedirExclusao(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Excluir'));
    await tester.pumpAndSettle();

    expect(api.chamadas, contains('DELETE /v1/devices/p1'));
    expect(find.text('Tela inicial'), findsOneWidget);
    expect(find.text('Pulseira excluída.'), findsOneWidget);
    // Se ela voltar com o seq recomecado, as quedas nao podem ser ignoradas.
    expect(preferencias.dedup, {'aabbccdd': 7});
    // Telefones de terceiros saem do aparelho junto com a pulseira.
    expect(preferencias.contatosSms.containsKey('01020304'), isFalse);
  });

  testWidgets('cancelar a confirmacao nao exclui nada', (tester) async {
    await abrir(tester);

    await pedirExclusao(tester);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(api.chamadas.where((c) => c.startsWith('DELETE')), isEmpty);
    expect(find.text('Sr. João'), findsOneWidget);
    expect(preferencias.dedup['01020304'], 1003);
  });
}
