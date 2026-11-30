import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'app_theme.dart';
import 'database/app_database.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // =============================================================
  // INITIALISATION API
  // =============================================================

  await Api.init();

  if (!kIsWeb) {
    await AppDatabase.instance.database;
  }

  // =============================================================
  // INITIALISATION THEME
  // =============================================================

  await AppTheme.init();

  // =============================================================
  // APPLICATION
  // =============================================================

  runApp(
    const GestionMaterielApp(),
  );
}

class GestionMaterielApp extends StatelessWidget {
  const GestionMaterielApp({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppTheme.isDark,
      builder: (
        context,
        isDark,
        _,
      ) {
        return MaterialApp(
          title: 'Gestion Matériel',

          debugShowCheckedModeBanner: false,

          themeMode: isDark
              ? ThemeMode.dark
              : ThemeMode.light,

          // =======================================================
          // LIGHT THEME
          // =======================================================

          theme: ThemeData(
            colorSchemeSeed:
                Colors.indigo,
            useMaterial3: true,
            brightness:
                Brightness.light,
          ),

          // =======================================================
          // DARK THEME
          // =======================================================

          darkTheme: ThemeData(
            colorSchemeSeed:
                Colors.indigo,
            useMaterial3: true,
            brightness:
                Brightness.dark,
          ),

          home: Api.isAuthenticated
              ? const HomeShell()
              : const LoginScreen(),
        );
      },
    );
  }
}