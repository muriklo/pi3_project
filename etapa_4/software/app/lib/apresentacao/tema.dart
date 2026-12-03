import 'package:flutter/material.dart';

/// Cor de emergencia: o vermelho do Material 3, com contraste AA sobre branco.
const corEmergencia = Color(0xFFB3261E);

/// Tema com os criterios da Secao 3: botoes grandes (area de toque bem acima
/// de 48 dp), texto que respeita o tamanho de fonte do sistema.
ThemeData temaSysCare(Brightness brilho) {
  final esquema = ColorScheme.fromSeed(seedColor: const Color(0xFF0E6B5C), brightness: brilho);
  const textoBotao = TextStyle(fontSize: 18, fontWeight: FontWeight.w600);
  final cantos = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    colorScheme: esquema,
    // Botoes ocupam a largura da coluna: nunca os coloque dentro de um Row.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: textoBotao,
        shape: cantos,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: textoBotao,
        shape: cantos,
      ),
    ),
    // Cartoes planos com borda fina: o que separa as partes e o espaco, nao a sombra.
    cardTheme: CardThemeData(
      elevation: 0,
      color: esquema.surfaceContainerLow,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: esquema.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    appBarTheme: const AppBarTheme(centerTitle: false),
    navigationBarTheme: NavigationBarThemeData(
      labelTextStyle: WidgetStateProperty.resolveWith(
        (estados) => TextStyle(
          fontSize: 14,
          fontWeight: estados.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
    listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
  );
}

/// Nivel de um aviso de situacao. Sempre com icone e texto, nunca so a cor.
enum NivelStatus { ok, atencao, problema, neutro }

/// Fundo e texto do cartao de situacao, nos dois temas.
(Color fundo, Color texto) coresStatus(BuildContext context, NivelStatus nivel) {
  final cores = Theme.of(context).colorScheme;
  final escuro = Theme.of(context).brightness == Brightness.dark;
  return switch (nivel) {
    NivelStatus.ok => (cores.primaryContainer, cores.onPrimaryContainer),
    NivelStatus.problema => (cores.errorContainer, cores.onErrorContainer),
    NivelStatus.atencao =>
      escuro ? (const Color(0xFF4A3300), const Color(0xFFFFDDA8)) : (const Color(0xFFFFEFC9), const Color(0xFF5C3B00)),
    NivelStatus.neutro => (cores.surfaceContainerHigh, cores.onSurface),
  };
}
