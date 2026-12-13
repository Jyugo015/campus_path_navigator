import 'package:flutter/material.dart';

class AppTheme {
  static const Color primaryNavy = Color(0xFF0D2754);
  static const Color primaryBlue = Color(0xFF1565C0);
  static const Color backgroundLight = Color(0xFFF5F7FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF0D1B3E);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFEAB308);
  static const Color danger = Color(0xFFEF4444);
  static const Color chipBackground = Color(0xFFEEF2FF);

  static ThemeData get lightTheme => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryNavy,
          primary: primaryNavy,
          onPrimary: Colors.white,
          surface: surface,
        ),
        scaffoldBackgroundColor: backgroundLight,
        // Every AppBar in the app sits on a dark background (primaryNavy, or
        // black for the photo viewer), so the defaults here are the dark-bar
        // ones. The single light bar — Edit Profile — sets its own colours.
        //
        // titleTextStyle MUST carry the colour. AppBar resolves it as
        //   widget.titleTextStyle ?? appBarTheme.titleTextStyle
        //     ?? defaults.titleTextStyle?.copyWith(color: foregroundColor)
        // so `foregroundColor` only reaches the title on that last branch:
        // once this style exists, a colour omitted here is NOT filled in from
        // foregroundColor, and the title renders in the ambient text colour.
        // That was the invisible dark-on-navy title.
        appBarTheme: const AppBarTheme(
          backgroundColor: primaryNavy,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 1,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryNavy,
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            // Horizontal padding matters for buttons sized to their content —
            // a bare `vertical: 16` left the label touching both edges. The
            // full-width buttons are already wider than their text, so this
            // costs them nothing.
            padding:
                const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF1F5F9),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: primaryBlue, width: 1.5),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          color: Colors.white,
        ),
      );
}
