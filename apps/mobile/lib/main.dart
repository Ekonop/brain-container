import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/api_client.dart';
import 'core/chat_history.dart';
import 'features/connect/connect_screen.dart';
import 'features/home/home_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('offline_upload_queue');
  await Hive.openBox(ChatHistory.boxName);
  await ApiClient.instance.configureFromStorage();
  runApp(const ProviderScope(child: BrainContainerApp()));
}

/// Dark, quiet, Linear-inspired theme: near-black surfaces, one accent,
/// no decoration that does not carry information.
ThemeData brainTheme() {
  const accent = Color(0xFF5EEAD4); // teal-300
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
  ).copyWith(
    surface: const Color(0xFF101216),
    primary: accent,
    onPrimary: const Color(0xFF04211C),
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFF0B0D10),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF0B0D10),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: const Color(0xFF14171D),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF232833)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF14171D),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF232833)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF232833)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accent),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: Color(0xFF2A303C)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Color(0xFF0E1014),
      indicatorColor: Color(0xFF1C2A28),
    ),
  );
}

class BrainContainerApp extends StatelessWidget {
  const BrainContainerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final configured = ApiClient.instance.isConfigured;
    return MaterialApp(
      title: 'Brain Container',
      theme: brainTheme(),
      home: configured ? const HomeShell() : const ConnectScreen(),
    );
  }
}
