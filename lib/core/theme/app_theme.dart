import 'package:flutter/material.dart';

class AppTheme {
  static const Color obsidian = Color(0xFF0A0A0B);
  static const Color surfaceObsidian = Color(0xFF161618);
  static const Color electricCyan = Color(0xFF00E5FF);
  static const Color electricCyanDim = Color(0x3300E5FF);
  static const Color emergencyRed = Color(0xFFFF2A2A);
  static const Color textMain = Colors.white;
  static const Color textMuted = Color(0xFF8A8A93);

  static final ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: obsidian,
    primaryColor: electricCyan,
    fontFamily: 'Inter',
    colorScheme: const ColorScheme.dark(
      primary: electricCyan,
      secondary: emergencyRed,
      background: obsidian,
      surface: surfaceObsidian,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: obsidian,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        color: textMain,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: 2,
      ),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: surfaceObsidian,
      selectedItemColor: electricCyan,
      unselectedItemColor: textMuted,
      type: BottomNavigationBarType.fixed,
    ),
  );

  static BoxDecoration glassDecoration() {
    return BoxDecoration(
      color: surfaceObsidian.withOpacity(0.6),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: electricCyan.withOpacity(0.15)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.5),
          blurRadius: 32,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}
