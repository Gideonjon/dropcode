import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// DropCode brand colours (see the DropCode design system).
class DC {
  static const lime = Color(0xFFC5F04A);
  static const vault = Color(0xFF0B3D2E);
  static const vaultDeep = Color(0xFF06281E);
  static const vaultMid = Color(0xFF13775A);
  static const vaultSoft = Color(0xFFE2F2EA);
  static const ink = Color(0xFF0F1F19);
  static const inkMuted = Color(0xFF4F5F58);
  static const surface = Color(0xFFF7F7F2);
  static const raised = Colors.white;
  static const sunken = Color(0xFFEEEFE7);
  static const line = Color(0xFFDCE3DD);
  static const locked = Color(0xFF9A4A06);
  static const lockedSoft = Color(0xFFFDF0D2);
  static const paid = Color(0xFF13775A);
  static const paidSoft = Color(0xFFE2F2EA);
  static const refunded = Color(0xFF2F5DA8);
  static const refundedSoft = Color(0xFFE6EEFA);
  static const danger = Color(0xFFB42318);
  static const dangerSoft = Color(0xFFFDECEA);
}

TextStyle display(double size, {Color color = DC.ink, FontWeight weight = FontWeight.w800, double height = 1.0}) {
  try {
    return GoogleFonts.getFont('Bricolage Grotesque',
        fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: -size * 0.03);
  } catch (_) {
    // Older google_fonts versions may not list Bricolage Grotesque: fall back to the body face.
    return GoogleFonts.plusJakartaSans(fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: -size * 0.03);
  }
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: DC.vault, primary: DC.vault, secondary: DC.lime, surface: DC.surface),
    scaffoldBackgroundColor: DC.surface,
  );
  final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(bodyColor: DC.ink, displayColor: DC.ink);
  return base.copyWith(
    textTheme: text,
    appBarTheme: const AppBarTheme(backgroundColor: DC.surface, foregroundColor: DC.ink, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: DC.raised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: DC.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: DC.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: DC.vaultMid, width: 2)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: DC.ink),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: DC.raised,
      indicatorColor: DC.lime,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
    ),
  );
}
