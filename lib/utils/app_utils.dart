// ===== lib/utils/app_utils.dart =====
import 'package:flutter/material.dart';
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

class AppDatabase {
  AppDatabase._();

  static final DatabaseReference ref = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: 'https://my-iot-app-3d913-default-rtdb.asia-southeast1.firebasedatabase.app/',
  ).ref();
}

// ════════════════════════════════════════════════════════════════════════════════
// AppUtils — Fungsi & widget bersama
// ════════════════════════════════════════════════════════════════════════════════

class AppUtils {
  AppUtils._();

  // ── Format waktu relatif ──────────────────────────────────────────────────────
  /// Contoh: "Baru saja", "5 menit lalu", "2 jam lalu", "3 hari lalu"
  static String formatWaktuRelatif(DateTime? waktu) {
    if (waktu == null) return 'Tidak diketahui';
    final diff = DateTime.now().difference(waktu);
    if (diff.inSeconds < 60)  return 'Baru saja';
    if (diff.inMinutes < 60)  return '${diff.inMinutes} menit lalu';
    if (diff.inHours   < 24)  return '${diff.inHours} jam lalu';
    if (diff.inDays    < 7)   return '${diff.inDays} hari lalu';
    return '${waktu.day}/${waktu.month}/${waktu.year}';
  }

  // ── Format waktu lengkap ──────────────────────────────────────────────────────
  /// Contoh: "19/5/2025 14:30"
  static String formatWaktuLengkap(DateTime? waktu) {
    if (waktu == null) return 'Tidak diketahui';
    return '${waktu.day}/${waktu.month}/${waktu.year} '
        '${waktu.hour.toString().padLeft(2, '0')}:'
        '${waktu.minute.toString().padLeft(2, '0')}';
  }

  // ── Format waktu singkat ──────────────────────────────────────────────────────
  /// Contoh: "14:30"
  static String formatJam(DateTime waktu) {
    return '${waktu.hour.toString().padLeft(2, '0')}:'
        '${waktu.minute.toString().padLeft(2, '0')}';
  }

  // ── Info perangkat ────────────────────────────────────────────────────────────
  /// Mengembalikan nama, ikon, dan warna berdasarkan ID perangkat
  static DeviceInfo infoPerangkat(String device) {
    switch (device.toLowerCase()) {
      case 'fan':
        return DeviceInfo(
          nama:  'Kipas',
          ikon:  Icons.mode_fan_off,
          warna: AppTheme.fanColor,
        );
      case 'pump':
        return DeviceInfo(
          nama:  'Pompa Air',
          ikon:  Icons.water_outlined,
          warna: AppTheme.pumpColor,
        );
      case 'light':
        return DeviceInfo(
          nama:  'Lampu',
          ikon:  Icons.light_outlined,
          warna: AppTheme.lightColor,
        );
      case 'fertilizer':
        return DeviceInfo(
          nama:  'Pupuk',
          ikon:  Icons.grass_outlined,
          warna: AppTheme.fertilizerColor,
        );
      default:
        return DeviceInfo(
          nama:  device.toUpperCase(),
          ikon:  Icons.device_unknown_outlined,
          warna: AppTheme.textLight,
        );
    }
  }

  // ── Tampilkan snackbar ────────────────────────────────────────────────────────
  static void tampilkanSnackbar(
    BuildContext context,
    String pesan, {
    required bool isError,
    Duration durasi = const Duration(seconds: 4),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(pesan, style: const TextStyle(fontSize: 14)),
          ),
        ]),
        backgroundColor: isError ? AppTheme.danger : AppTheme.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
        duration: durasi,
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// DeviceInfo — Model info perangkat
// ════════════════════════════════════════════════════════════════════════════════

class DeviceInfo {
  final String   nama;
  final IconData ikon;
  final Color    warna;

  const DeviceInfo({
    required this.nama,
    required this.ikon,
    required this.warna,
  });
}

// ════════════════════════════════════════════════════════════════════════════════
// TombolKembali — Widget tombol kembali bersama
// ════════════════════════════════════════════════════════════════════════════════

class TombolKembali extends StatelessWidget {
  const TombolKembali({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Container(
        width:  42,
        height: 42,
        decoration: BoxDecoration(
          color:  AppTheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.border),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.06),
              blurRadius: 8,
            ),
          ],
        ),
        child: const Icon(
          Icons.arrow_back_rounded,
          color: AppTheme.textDark,
          size:  20,
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// LangkahVerifikasi — Widget langkah-langkah bersama (register & forgot password)
// ════════════════════════════════════════════════════════════════════════════════

class LangkahVerifikasi extends StatelessWidget {
  final String  nomor;
  final IconData ikon;
  final String  teks;
  final bool    isLast;

  const LangkahVerifikasi({
    Key? key,
    required this.nomor,
    required this.ikon,
    required this.teks,
    this.isLast = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(children: [
        Container(
          width:  24,
          height: 24,
          decoration: const BoxDecoration(
            color: AppTheme.primary,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              nomor,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Icon(ikon, size: 16, color: AppTheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            teks,
            style: const TextStyle(fontSize: 13, color: AppTheme.textMid),
          ),
        ),
      ]),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// KartuFormAuth — Wrapper kartu form bersama (login, register, forgot password)
// ════════════════════════════════════════════════════════════════════════════════

class KartuFormAuth extends StatelessWidget {
  final Widget child;

  const KartuFormAuth({Key? key, required this.child}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// FieldFormAuth — Input field bersama untuk halaman autentikasi
// ════════════════════════════════════════════════════════════════════════════════

class FieldFormAuth extends StatelessWidget {
  final TextEditingController controller;
  final String label, hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;

  const FieldFormAuth({
    Key? key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.obscureText = false,
    this.suffixIcon,
    this.validator,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppTheme.textDark,
        ),
      ),
      const SizedBox(height: 8),
      TextFormField(
        controller:   controller,
        keyboardType: keyboardType,
        obscureText:  obscureText,
        style: const TextStyle(color: AppTheme.textDark, fontSize: 15),
        decoration: InputDecoration(
          hintText:  hint,
          hintStyle: const TextStyle(
              color: AppTheme.textLight, fontSize: 14),
          prefixIcon: Icon(icon, color: AppTheme.primary, size: 20),
          suffixIcon: suffixIcon,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        validator: validator,
      ),
    ]);
  }
}