import 'package:flutter/material.dart';

/// Identidade visual suave (rosa) da Lojinha da Vits.
ThemeData temaGrowMarket() {
  final esquema = ColorScheme.fromSeed(
    seedColor: const Color(0xFFD9719F),
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: const Color(0xFFFFF8FA),
    appBarTheme: AppBarTheme(
      backgroundColor: esquema.primaryContainer,
      foregroundColor: esquema.onPrimaryContainer,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
  );
}
