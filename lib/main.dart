import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const ScoreSimApp());
}

class ScoreSimApp extends StatelessWidget {
  const ScoreSimApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Score Sim',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0A0A), // Deep Black
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFD4AF37), // Classic Gold
          secondary: Color(0xFFF3E5AB), // Soft Champagne Gold
          surface: Color(0xFF141414), // Elevated Card Black
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(
            0xFF0A0A0A,
          ), // Blends seamlessly into background
          foregroundColor: Color(0xFFD4AF37), // Gold title & back arrow
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Color(0xFF141414),
        ),
        dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF141414)),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1A1A1A),
          labelStyle: const TextStyle(color: Color(0xFFA1A1AA)),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(
              color: const Color(0xFFD4AF37).withValues(alpha: 0.35),
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
