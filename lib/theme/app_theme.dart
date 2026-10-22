// ===== lib/theme/app_theme.dart =====
import 'package:flutter/material.dart';

// ════════════════════════════════════════════════════════════════════════════════
// AppTheme — Token desain bersama (Blue & White Minimalist)
// Gunakan class ini di semua halaman, tidak perlu mendefinisikan ulang _BT
// ════════════════════════════════════════════════════════════════════════════════

class AppTheme {
  AppTheme._();

  // ── Warna utama ───────────────────────────────────────────────────────────────
  static const primary      = Color(0xFF1976D2);
  static const primaryDark  = Color(0xFF1565C0);
  static const primarySoft  = Color(0xFFE3F2FD);

  // ── Latar & permukaan ─────────────────────────────────────────────────────────
  static const background   = Color(0xFFF5F9FF);
  static const surface      = Color(0xFFFFFFFF);
  static const border       = Color(0xFFBBDEFB);
  static const inputBg      = Color(0xFFF8FBFF);

  // ── Teks ──────────────────────────────────────────────────────────────────────
  static const textDark     = Color(0xFF0D1B2A);
  static const textMid      = Color(0xFF455A64);
  static const textLight    = Color(0xFF90A4AE);

  // ── Status ────────────────────────────────────────────────────────────────────
  static const danger       = Color(0xFFD32F2F);
  static const success      = Color(0xFF388E3C);
  static const warning      = Color(0xFFF57C00);
  static const info         = Color(0xFF1565C0);

  // ── Warna perangkat ───────────────────────────────────────────────────────────
  static const fanColor        = Color(0xFF1E88E5);
  static const pumpColor       = Color(0xFF0097A7);
  static const lightColor      = Color(0xFFFB8C00);
  static const fertilizerColor = Color(0xFF43A047);

  // ── Warna grafik ──────────────────────────────────────────────────────────────
  static const chartTemp    = Color(0xFFE53935);
  static const chartHumid   = Color(0xFF1976D2);
  static const chartGrid    = Color(0xFFE2E8F0);
  static const chartOptimal = Color(0xFF43A047);

  // ── MaterialApp ThemeData ─────────────────────────────────────────────────────
  static ThemeData get themeData => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: background,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.light,
      surface: surface,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      elevation: 0,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: inputBg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: danger, width: 1.8),
      ),
    ),
  );
}