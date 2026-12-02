import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'core/theme.dart';
import 'data/database.dart';
import 'ui/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // No Chrome o SQLite roda em WebAssembly; no Android vale o sqflite padrão.
  if (kIsWeb) {
    databaseFactory = databaseFactoryFfiWeb;
  }
  await initializeDateFormatting('pt_BR');
  Intl.defaultLocale = 'pt_BR';
  await AppDatabase.instance.db; // copia o growmarket.db (asset) na 1ª execução
  runApp(const GrowMarketApp());
}

class GrowMarketApp extends StatelessWidget {
  const GrowMarketApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GrowMarket',
      debugShowCheckedModeBanner: false,
      theme: temaGrowMarket(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const LoginScreen(),
    );
  }
}
