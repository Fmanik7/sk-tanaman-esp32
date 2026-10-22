// ===== lib/screens/home_screen.dart =====
import 'dart:async';
import 'package:my_iot_app/screens/analytics_screen.dart';
import 'package:my_iot_app/screens/history_screen.dart';
import 'package:my_iot_app/screens/notifications_screen.dart';
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

// ════════════════════════════════════════════════════════════════════════════════
// HomeScreen — Wrapper navigasi utama dengan Bottom Navigation Bar
// ════════════════════════════════════════════════════════════════════════════════

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  // Jumlah notifikasi belum-baca — diupdate HANYA oleh NotificationsScreen
  // via onUnreadCountChanged. HomeScreen tidak punya listener Firestore sendiri.
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 1), _checkEmailVerification);
  }

  Future<void> _checkEmailVerification() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await user.reload();
      final u = FirebaseAuth.instance.currentUser;
      if (u != null && u.emailVerified) {
        await AppDatabase.ref.child('users/${u.uid}').update({
          'emailVerified': true,
          'loginAt':   ServerValue.timestamp,
          'email':        u.email,
        });
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        backgroundColor: AppTheme.surface,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.danger.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.logout_outlined,
                color: AppTheme.danger, size: 22),
          ),
          const SizedBox(width: 12),
          const Text('Keluar',
              style: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 17)),
        ]),
        content: const Text(
          'Apakah Anda yakin ingin keluar dari aplikasi?',
          style: TextStyle(
              color: AppTheme.textMid, fontSize: 14, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal',
                style: TextStyle(color: AppTheme.textLight)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Keluar',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (konfirmasi == true) {
      await FirebaseAuth.instance.signOut();
    }
  }

  // NotificationsScreen hidup terus di IndexedStack — ia akan memanggil
  // onUnreadCountChanged setiap kali jumlah berubah (baca, sensor baru, dll).
  // HomeScreen cukup menyimpan nilainya di _unreadCount.
  List<Widget> get _pages => [
    _BerandaTab(onLogout: _logout),
    const AnalyticsScreen(),
    const HistoryScreen(),
    NotificationsScreen(
      onUnreadCountChanged: (n) {
        if (mounted) setState(() => _unreadCount = n);
      },
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        border: const Border(
            top: BorderSide(color: AppTheme.border, width: 1)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(index: 0, icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded, label: 'Beranda'),
              _navItem(index: 1, icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded, label: 'Analitik'),
              _navItem(index: 2, icon: Icons.history_outlined,
                  activeIcon: Icons.history_rounded, label: 'Riwayat'),
              _navItemWithBadge(
                index:      3,
                icon:       Icons.notifications_outlined,
                activeIcon: Icons.notifications_rounded,
                label:      'Notifikasi',
                badgeCount: _unreadCount,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
  }) {
    final isActive = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? AppTheme.primary.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            isActive ? activeIcon : icon,
            color: isActive ? AppTheme.primary : AppTheme.textLight,
            size: 24,
          ),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                fontSize: 11,
                fontWeight:
                    isActive ? FontWeight.w700 : FontWeight.w400,
                color: isActive ? AppTheme.primary : AppTheme.textLight,
              )),
        ]),
      ),
    );
  }

  Widget _navItemWithBadge({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int badgeCount,
  }) {
    final isActive = _currentIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _currentIndex = index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? AppTheme.primary.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            Icon(
              isActive ? activeIcon : icon,
              color: isActive ? AppTheme.primary : AppTheme.textLight,
              size: 24,
            ),
            if (badgeCount > 0)
              Positioned(
                right: -6, top: -4,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: Container(
                    key: ValueKey(badgeCount),
                    constraints: const BoxConstraints(
                        minWidth: 16, minHeight: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.danger,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                fontSize: 11,
                fontWeight:
                    isActive ? FontWeight.w700 : FontWeight.w400,
                color: isActive ? AppTheme.primary : AppTheme.textLight,
              )),
        ]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// _BerandaTab — Konten tab Beranda
// ════════════════════════════════════════════════════════════════════════════════

class _BerandaTab extends StatefulWidget {
  final VoidCallback onLogout;
  const _BerandaTab({required this.onLogout});

  @override
  State<_BerandaTab> createState() => _BerandaTabState();
}

class _BerandaTabState extends State<_BerandaTab> {

  bool _fanStatus        = false;
  bool _pumpStatus       = false;
  bool _lightStatus      = false;
  bool _fertilizerStatus = false;
  double _temperature    = 28.5;
  double _humidity       = 65.0;

  Timer? _pumpTimer;
  Timer? _fertilizerTimer;
  bool _pumpBerjalan        = false;
  bool _fertilizerBerjalan  = false;
  static const Duration _durasiPump = Duration(seconds: 5);
  static const Duration _durasiFertilizer = Duration(seconds: 3);

  final DatabaseReference _database = AppDatabase.ref;

  StreamSubscription? _sensorSub;
  StreamSubscription? _deviceSub;

  @override
  void initState() {
    super.initState();
    _listenSensor();
    _listenDevice();
  }

  @override
  void dispose() {
    _sensorSub?.cancel();
    _deviceSub?.cancel();
    _pumpTimer?.cancel();
    _fertilizerTimer?.cancel();
    super.dispose();
  }

  void _listenSensor() {
  _sensorSub = _database.child('sensors/current').onValue.listen((event) {
    final data = event.snapshot.value as Map?;
    if (event.snapshot.exists && data != null && mounted) {
      setState(() {
        _temperature = ((data['temperature'] as num?) ?? 28.5).toDouble();
        _humidity    = ((data['humidity']    as num?) ?? 65.0).toDouble();
      });
    }
  });
}

  void _listenDevice() {
  _deviceSub = _database.child('devices/relays').onValue.listen((event) {
    final data = event.snapshot.value as Map?;
    if (event.snapshot.exists && data != null && mounted) {
      setState(() {
        _fanStatus        = data['fan']        ?? false;
        _pumpStatus       = data['pump']       ?? false;
        _lightStatus      = data['light']      ?? false;
        _fertilizerStatus = data['fertilizer'] ?? false;
      });
    }
  });
}

  Future<void> _toggleDevice(String device, bool status) async {
  final info = AppUtils.infoPerangkat(device);
  try {
    await _database.child('devices/relays').update({
      device: status,
      '${device}_updated_at': ServerValue.timestamp,
    });
    await _database.child('history').push().set({
      'device':    device,
      'status':    status,
      'action':    status ? 'dinyalakan' : 'dimatikan',
      'timestamp': ServerValue.timestamp,
    });
    if (mounted) {
        AppUtils.tampilkanSnackbar(
          context,
          '${info.nama} ${status ? 'dinyalakan' : 'dimatikan'}',
          isError: false,
          durasi: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (mounted) {
        AppUtils.tampilkanSnackbar(context, 'Gagal: $e', isError: true);
      }
    }
  }
  Future<void> _aktivasiMomentary(String device) async {
    final sudahBerjalan = device == 'pump' ? _pumpBerjalan : _fertilizerBerjalan;
    if (sudahBerjalan) return; // abaikan tap ganda saat masih berjalan

    setState(() {
      if (device == 'pump') _pumpBerjalan = true;
      else _fertilizerBerjalan = true;
    });

    await _toggleDevice(device, true);

    final durasi = device == 'pump' ? _durasiPump : _durasiFertilizer;
    final timer = Timer(durasi, () async {
      await _toggleDevice(device, false);
      if (mounted) {
        setState(() {
          if (device == 'pump') _pumpBerjalan = false;
          else _fertilizerBerjalan = false;
        });
      }
    });

    if (device == 'pump') _pumpTimer = timer;
    else _fertilizerTimer = timer;
  }

  @override
  Widget build(BuildContext context) {
    final jumlahAktif = [_fanStatus, _pumpStatus, _lightStatus, _fertilizerStatus]
        .where((s) => s).length;
    final kondisiOptimal = _temperature >= 18 && _temperature <= 27 &&
        _humidity >= 40 && _humidity <= 70;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // App Bar
          SliverAppBar(
            expandedHeight: 140,
            floating: false,
            pinned: true,
            backgroundColor: AppTheme.primary,
            elevation: 0,
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                tooltip: 'Keluar',
                icon: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.logout_outlined,
                      color: Colors.white, size: 18),
                ),
                onPressed: widget.onLogout,
              ),
              const SizedBox(width: 4),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                color: AppTheme.primary,
                child: Stack(children: [
                  Positioned(
                    top: -40, right: -40,
                    child: Container(
                      width: 160, height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -30, left: 60,
                    child: Container(
                      width: 100, height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 20, left: 20,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Rumah Flora',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            )),
                        const SizedBox(height: 4),
                        Row(children: [
                          Container(
                            width: 7, height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: kondisiOptimal
                                  ? Colors.greenAccent
                                  : Colors.orangeAccent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            kondisiOptimal
                                ? 'Semua kondisi optimal'
                                : '$jumlahAktif perangkat aktif',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.80),
                              fontSize: 13,
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),

          // Body
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Kartu sensor
                  Row(children: [
                    Expanded(child: _kartuSensor(
                      label:   'Suhu',
                      nilai:   '${_temperature.toStringAsFixed(1)}°C',
                      icon:    Icons.thermostat_outlined,
                      status:  _temperature > 27
                          ? 'Terlalu Panas'
                          : _temperature < 18 ? 'Terlalu Dingin' : 'Optimal',
                      isOk:    _temperature >= 18 && _temperature <= 27,
                      warnaOk: AppTheme.chartTemp,
                      color:   _temperature > 27
                          ? AppTheme.danger
                          : _temperature < 18
                              ? const Color(0xFF1565C0)
                              : AppTheme.chartTemp,
                    )),
                    const SizedBox(width: 12),
                    Expanded(child: _kartuSensor(
                      label:   'Kelembapan',
                      nilai:   '${_humidity.toStringAsFixed(1)}%',
                      icon:    Icons.air_outlined,
                      status:  _humidity > 70
                          ? 'Terlalu Tinggi'
                          : _humidity < 40 ? 'Terlalu Rendah' : 'Optimal',
                      isOk:    _humidity >= 40 && _humidity <= 70,
                      warnaOk: AppTheme.chartHumid,
                      color:   _humidity > 70
                          ? const Color(0xFF0277BD)
                          : _humidity < 40
                              ? AppTheme.warning
                              : AppTheme.chartHumid,
                    )),
                  ]),
                  const SizedBox(height: 28),

                  // Header kontrol perangkat
                  const Text('Kontrol Perangkat',
                      style: TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800,
                        color: AppTheme.textDark, letterSpacing: -0.3,
                      )),
                  const SizedBox(height: 4),
                  const Text('Ketuk untuk mengaktifkan atau menonaktifkan',
                      style: TextStyle(
                          fontSize: 12, color: AppTheme.textLight)),
                  const SizedBox(height: 14),

                  ...[
                    ('fan',        _fanStatus),
                    ('pump',       _pumpStatus),
                    ('light',      _lightStatus),
                    ('fertilizer', _fertilizerStatus),
                  ].map((entry) {
                    final id     = entry.$1;
                    final status = entry.$2;
                    final info   = AppUtils.infoPerangkat(id);
                    final isMomentary = id == 'pump' || id == 'fertilizer';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: isMomentary
                          ? _kartuPerangkatMomentary(
                              nama:      info.nama,
                              deskripsi: _deskripsiPerangkat(id),
                              icon:      info.ikon,
                              warna:     info.warna,
                              berjalan:  id == 'pump' ? _pumpBerjalan : _fertilizerBerjalan,
                              onTap:     () => _aktivasiMomentary(id),
                              durasi:    id == 'pump' ? _durasiPump : _durasiFertilizer,
                            )
                          : _kartuPerangkat(
                              nama:      info.nama,
                              deskripsi: _deskripsiPerangkat(id),
                              icon:      info.ikon,
                              warna:     info.warna,
                              status:    status,
                              onChanged: (v) => _toggleDevice(id, v),
                            ),
                    );
                  }),
                  const SizedBox(height: 18),

                  _kartuRingkasan(jumlahAktif, kondisiOptimal),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _deskripsiPerangkat(String id) {
    switch (id) {
      case 'fan':        return 'Sirkulasi udara';
      case 'pump':       return 'Penyiraman tanaman';
      case 'light':      return 'Pencahayaan tumbuh';
      case 'fertilizer': return 'Pemberi nutrisi';
      default:           return id;
    }
  }

  Widget _kartuSensor({
    required String label, required String nilai,
    required IconData icon, required String status,
    required bool isOk, required Color color,
    required Color warnaOk,
  }) {
    final warnaAktif = isOk ? warnaOk : color;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: isOk
                ? warnaOk.withValues(alpha: 0.25)
                : color.withValues(alpha: 0.30)),
        boxShadow: [
          BoxShadow(
            color: warnaAktif.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(icon, color: warnaAktif, size: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: warnaAktif.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                  color: warnaAktif.withValues(alpha: 0.25)),
            ),
            child: Text(
              status,
              style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700,
                color: warnaAktif,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Text(nilai,
            style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800,
              color: warnaAktif,
              letterSpacing: -0.5,
            )),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: AppTheme.textLight)),
      ]),
    );
  }

  Widget _kartuPerangkat({
    required String nama, required String deskripsi,
    required IconData icon, required Color warna,
    required bool status, required Function(bool) onChanged,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: status
            ? warna.withValues(alpha: 0.05)
            : AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: status
              ? warna.withValues(alpha: 0.35)
              : AppTheme.border,
          width: status ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: status
                ? warna.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 46, height: 46,
          decoration: BoxDecoration(
            color: status
                ? warna.withValues(alpha: 0.12)
                : AppTheme.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: status
                    ? warna.withValues(alpha: 0.25)
                    : AppTheme.border),
          ),
          child: Icon(icon,
              color: status ? warna : AppTheme.textLight, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(nama,
                style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700,
                  color: status ? warna : AppTheme.textDark,
                )),
            const SizedBox(height: 2),
            Text(
              status ? '$deskripsi • Aktif' : '$deskripsi • Standby',
              style: TextStyle(
                fontSize: 12,
                color: status
                    ? warna.withValues(alpha: 0.75)
                    : AppTheme.textLight,
              ),
            ),
          ]),
        ),
        Switch(
          value: status,
          onChanged: onChanged,
          activeColor: warna,
          activeTrackColor: warna.withValues(alpha: 0.25),
          inactiveThumbColor: AppTheme.textLight.withValues(alpha: 0.5),
          inactiveTrackColor: AppTheme.border,
        ),
      ]),
    );
  }

Widget _kartuPerangkatMomentary({
    required String nama, required String deskripsi,
    required IconData icon, required Color warna,
    required bool berjalan, required VoidCallback onTap,
    required Duration durasi,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: berjalan ? warna.withValues(alpha: 0.05) : AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: berjalan ? warna.withValues(alpha: 0.35) : AppTheme.border,
          width: berjalan ? 1.5 : 1,
        ),
      ),
      child: Row(children: [
        Container(
          width: 46, height: 46,
          decoration: BoxDecoration(
            color: berjalan ? warna.withValues(alpha: 0.12) : AppTheme.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: berjalan ? warna.withValues(alpha: 0.25) : AppTheme.border),
          ),
          child: Icon(icon, color: berjalan ? warna : AppTheme.textLight, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nama,
                style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700,
                  color: berjalan ? warna : AppTheme.textDark,
                )),
            const SizedBox(height: 2),
            Text(
              berjalan ? 'Sedang menyiram... (${durasi.inSeconds}s)' : deskripsi,
              style: TextStyle(
                fontSize: 12,
                color: berjalan ? warna.withValues(alpha: 0.75) : AppTheme.textLight,
              ),
            ),
          ]),
        ),
        SizedBox(
          width: 90,
          child: ElevatedButton(
            onPressed: berjalan ? null : onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: warna,
              foregroundColor: Colors.white,
              disabledBackgroundColor: warna.withValues(alpha: 0.35),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: berjalan
                ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : const Text('Siram', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }

  Widget _kartuRingkasan(int jumlahAktif, bool kondisiOptimal) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primary,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.dashboard_outlined,
              color: Colors.white70, size: 16),
          SizedBox(width: 8),
          Text('Ringkasan Hari Ini',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _itemStat(Icons.power_settings_new_outlined,
                '$jumlahAktif', 'Aktif'),
            _dividerVertikal(),
            _itemStat(Icons.thermostat_outlined,
                '${_temperature.toStringAsFixed(1)}°', 'Suhu'),
            _dividerVertikal(),
            _itemStat(Icons.water_drop_outlined,
                '${_humidity.toStringAsFixed(1)}%', 'Kelembapan'),
            _dividerVertikal(),
            _itemStat(
              kondisiOptimal
                  ? Icons.check_circle_outline
                  : Icons.warning_amber_outlined,
              kondisiOptimal ? 'Baik' : 'Perlu',
              'Status',
            ),
          ],
        ),
      ]),
    );
  }

  Widget _itemStat(IconData icon, String nilai, String label) {
    return Column(children: [
      Icon(icon, color: Colors.white70, size: 20),
      const SizedBox(height: 5),
      Text(nilai,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 14, fontWeight: FontWeight.w800)),
      Text(label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.60),
            fontSize: 11,
          )),
    ]);
  }

  Widget _dividerVertikal() => Container(
        width: 1, height: 36,
        color: Colors.white.withValues(alpha: 0.15),
      );
}