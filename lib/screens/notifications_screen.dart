// ===== lib/screens/notifications_screen.dart =====
import 'dart:async';
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_iot_app/utils/notification_service.dart';

// ════════════════════════════════════════════════════════════════════════════════
// Models
// ════════════════════════════════════════════════════════════════════════════════

enum TipeNotifikasi    { peringatan, aktivitas }
enum TingkatKeparahan { info, peringatan, bahaya, optimal }

class ItemNotifikasi {
  final String id, judul, subjudul;
  final DateTime waktu;
  final TipeNotifikasi tipe;
  final TingkatKeparahan tingkat;
  final String? kind; // tambahan, untuk keperluan internal (misal: "suhu_tinggi")
  bool sudahDibaca;

  ItemNotifikasi({
    required this.id,
    required this.judul,
    required this.subjudul,
    required this.waktu,
    required this.tipe,
    required this.tingkat,
    this.kind,
    this.sudahDibaca = false,
  });
}

// ════════════════════════════════════════════════════════════════════════════════
// NotificationsScreen
// ════════════════════════════════════════════════════════════════════════════════

class NotificationsScreen extends StatefulWidget {
  /// Dipanggil setiap kali jumlah notifikasi belum-baca berubah.
  /// Homepage cukup menyimpan nilai ini dan menampilkannya di badge.
  final ValueChanged<int>? onUnreadCountChanged;

  /// Kompatibilitas mundur — jika homepage masih pakai VoidCallback lama.
  final VoidCallback? onRead;

  const NotificationsScreen({
    Key? key,
    this.onUnreadCountChanged,
    this.onRead,
  }) : super(key: key);

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
      
  String? _statusSensorSebelumnya;
  
  late TabController _tabController;
  final DatabaseReference _database = AppDatabase.ref;

  StreamSubscription? _sensorSubscription;
  StreamSubscription? _historySubscription;

  List<ItemNotifikasi> _peringatan = [];
  List<ItemNotifikasi> _aktivitas  = [];

  // true selama prefs belum selesai dimuat — listener tidak boleh emit dulu
  bool _isLoading       = true;
  bool _prefsTermuat    = false;
  bool _baselinePeringatan = false;
  bool _baselineAktivitas  = false;
  
  final Set<String> _idSudahDibaca = {};
  static const String _prefsKey = 'notification_read_ids';

  // Cache jumlah belum-baca terakhir yang dikirim ke homepage
  // agar kita tidak memanggil callback jika nilainya tidak berubah
  int _cachedUnreadCount = -1;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _muatIdDibaca().then((_) {
      _prefsTermuat = true;
      _mulaiDengarkan();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _sensorSubscription?.cancel();
    _historySubscription?.cancel();
    super.dispose();
  }

  // ── SharedPreferences ─────────────────────────────────────────────────────────

  Future<void> _muatIdDibaca() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Muat semua id yang sudah pernah dibaca
      _idSudahDibaca.addAll(prefs.getStringList(_prefsKey) ?? []);
    } catch (_) {}
  }

  Future<void> _simpanIdDibaca() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, _idSudahDibaca.toList());
    } catch (_) {}
  }

  // ── Kirim jumlah unread ke homepage ──────────────────────────────────────────
  // Dipanggil setiap kali _idSudahDibaca atau daftar notifikasi berubah.
  // Hanya memanggil callback jika nilainya benar-benar berbeda.
  void _notifikasiPerubahanUnread() {
    if (!mounted) return;
    final total = _belumDibacaPeringatan + _belumDibacaAktivitas;
    if (total == _cachedUnreadCount) return;
    _cachedUnreadCount = total;
    widget.onUnreadCountChanged?.call(total);
  }

  // ── Firestore listeners ───────────────────────────────────────────────────────

  void _mulaiDengarkan() {
    if (FirebaseAuth.instance.currentUser == null) return;

    // ── Tab Peringatan ────────────────────────────────────────────────────────
    _sensorSubscription = _database
    .child('sensor_history')
    .orderByChild('timestamp')
    .limitToLast(200)
    .onValue
    .listen((event) {
  if (!mounted || FirebaseAuth.instance.currentUser == null) return;
  if (!_prefsTermuat) return;

  final List<ItemNotifikasi> baru = [];

  if (event.snapshot.exists) {
    DateTime? tsTerbaruStatus;
    double?   suhuUntukStatus;
    double?   humidUntukStatus;

    for (var child in event.snapshot.children) {
      final data  = Map<String, dynamic>.from(child.value as Map);
      final ts    = data['timestamp'] != null
          ? DateTime.fromMillisecondsSinceEpoch(data['timestamp'] as int)
          : DateTime.now();
      final suhu  = ((data['temperature'] as num?) ?? 0.0).toDouble();
      final humid = ((data['humidity']    as num?) ?? 0.0).toDouble();
      final docId = child.key!;

      if (tsTerbaruStatus == null || ts.isAfter(tsTerbaruStatus)) {
        tsTerbaruStatus  = ts;
        suhuUntukStatus  = suhu;
        humidUntukStatus = humid;
      }

      if (suhu > 27.0) {
        final id = '${docId}_suhu_tinggi';
          baru.add(ItemNotifikasi(
            id: id,
            judul: 'Suhu Terlalu Tinggi',
            subjudul:
                'Suhu mencapai ${suhu.toStringAsFixed(1)}°C — melebihi batas ideal 27°C',
            waktu: ts,
            tipe: TipeNotifikasi.peringatan,
            tingkat: suhu > 35
                ? TingkatKeparahan.bahaya
                : TingkatKeparahan.peringatan,
            kind: 'suhu_tinggi',
            sudahDibaca: _idSudahDibaca.contains(id),
          ));
        } else if (suhu < 18.0 && suhu > 0) {
          final id = '${docId}_suhu_rendah';
          baru.add(ItemNotifikasi(
            id: id,
            judul: 'Suhu Terlalu Rendah',
            subjudul:
                'Suhu turun ke ${suhu.toStringAsFixed(1)}°C — di bawah batas ideal 18°C',
            waktu: ts,
            tipe: TipeNotifikasi.peringatan,
            tingkat: TingkatKeparahan.peringatan,
            kind: 'suhu_rendah',
            sudahDibaca: _idSudahDibaca.contains(id),
          ));
        }

        if (humid > 70.0) {
          final id = '${docId}_humid_tinggi';
          baru.add(ItemNotifikasi(
            id: id,
            judul: 'Kelembapan Terlalu Tinggi',
            subjudul:
                'Kelembapan mencapai ${humid.toStringAsFixed(1)}% — melebihi batas ideal 70%',
            waktu: ts,
            tipe: TipeNotifikasi.peringatan,
            tingkat: humid > 80
                ? TingkatKeparahan.bahaya
                : TingkatKeparahan.peringatan,
            kind: 'humid_tinggi',
            sudahDibaca: _idSudahDibaca.contains(id),
          ));
        } else if (humid < 40.0 && humid > 0) {
          final id = '${docId}_humid_rendah';
          baru.add(ItemNotifikasi(
            id: id,
            judul: 'Kelembapan Terlalu Rendah',
            subjudul:
                'Kelembapan turun ke ${humid.toStringAsFixed(1)}% — di bawah batas ideal 40%',
            waktu: ts,
            tipe: TipeNotifikasi.peringatan,
            tingkat: TingkatKeparahan.peringatan,
            kind: 'humid_rendah',
            sudahDibaca: _idSudahDibaca.contains(id),
          ));
        }

        if (suhu >= 18 && suhu <= 27 && humid >= 40 && humid <= 70) {
          final id = '${docId}_optimal';
          baru.add(ItemNotifikasi(
            id: id,
            judul: 'Kondisi Optimal',
            subjudul:
                'Suhu ${suhu.toStringAsFixed(1)}°C & Kelembapan ${humid.toStringAsFixed(1)}% '
                '— keduanya dalam rentang ideal',
            waktu: ts,
            tipe: TipeNotifikasi.peringatan,
            tingkat: TingkatKeparahan.optimal,
            kind: 'optimal',
            sudahDibaca: _idSudahDibaca.contains(id),
          ));
        }
      }

      final idLamaPeringatan = _peringatan.map((n) => n.id).toSet();
      final idBaruPeringatan = baru.map((n) => n.id).toSet()
        .difference(idLamaPeringatan);

      if (_baselinePeringatan && idBaruPeringatan.isNotEmpty) {
        for (final n in baru.where((n) => idBaruPeringatan.contains(n.id))) {
          AppDatabase.ref.child('notifications').push().set({
            'kind':      n.kind,
            'severity':  n.tingkat.name,
            'title':     n.judul,
            'message':   n.subjudul,
            'timestamp': ServerValue.timestamp,
            'sourceId':  n.id,
          });
        }
      }
      _baselinePeringatan = true;

      // ── Push notification now fires only on a status transition ──────────────
      if (suhuUntukStatus != null && humidUntukStatus != null) {
        final statusBaru = _tentukanStatusSensor(suhuUntukStatus, humidUntukStatus);
        if (_statusSensorSebelumnya != null && statusBaru != _statusSensorSebelumnya) {
          NotificationService.instance.show(
            id: 'status_sensor_transition'.hashCode,
            title: _judulStatusSensor(statusBaru),
            body: _pesanStatusSensor(statusBaru, suhuUntukStatus, humidUntukStatus),
          );
        }
        _statusSensorSebelumnya = statusBaru;
      }

      baru.sort((a, b) => b.waktu.compareTo(a.waktu));

      if (mounted) {
        setState(() {
          _peringatan = baru;
          _isLoading  = false;
        });
        // Kirim jumlah terbaru ke homepage setelah rebuild selesai
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => _notifikasiPerubahanUnread());
      }
  } else {
      if (mounted) {
        setState(() {
          _peringatan = [];
          _isLoading  = false;
        });
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => _notifikasiPerubahanUnread());
      }
    }
    });

    // ── Tab Aktivitas ─────────────────────────────────────────────────────────
    _historySubscription = _database
      .child('history')
      .orderByChild('timestamp')
      .limitToLast(100)
      .onValue
      .listen((event) {
    if (!mounted || FirebaseAuth.instance.currentUser == null) return;
    if (!_prefsTermuat) return;

    final List<ItemNotifikasi> baru = [];

    if (event.snapshot.exists) {
      for (var child in event.snapshot.children) {
        final data   = Map<String, dynamic>.from(child.value as Map);
        final ts     = data['timestamp'] != null
            ? DateTime.fromMillisecondsSinceEpoch(data['timestamp'] as int)
            : DateTime.now();
        final device = (data['device'] ?? 'unknown') as String;
        final status = (data['status']  ?? false)    as bool;
        final info   = AppUtils.infoPerangkat(device);

        baru.add(ItemNotifikasi(
          id: child.key!,
          judul: '${info.nama} ${status ? 'Dinyalakan' : 'Dimatikan'}',
          subjudul:
              '${info.nama} ${status ? 'diaktifkan' : 'dinonaktifkan'} melalui aplikasi',
          waktu: ts,
          tipe: TipeNotifikasi.aktivitas,
          tingkat:
              status ? TingkatKeparahan.info : TingkatKeparahan.optimal,
          sudahDibaca: _idSudahDibaca.contains(child.key!),
        ));
      } // ← closes the for loop

      baru.sort((a, b) => b.waktu.compareTo(a.waktu));

      final idLamaAktivitas = _aktivitas.map((n) => n.id).toSet();
      final idBaruAktivitas = baru.map((n) => n.id).toSet()
          .difference(idLamaAktivitas);

      if (_baselineAktivitas && idBaruAktivitas.isNotEmpty) {
        for (final n in baru.where((n) => idBaruAktivitas.contains(n.id))) {
          AppDatabase.ref.child('notifications').push().set({
            'kind':      n.kind,
            'severity':  n.tingkat.name,
            'title':     n.judul,
            'message':   n.subjudul,
            'timestamp': ServerValue.timestamp,
            'sourceId':  n.id,
          });

          NotificationService.instance.show(
            id: n.id.hashCode,
            title: n.judul,
            body: n.subjudul,
          );
        }
      }
      _baselineAktivitas = true;

      if (mounted) {
        setState(() => _aktivitas = baru);
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => _notifikasiPerubahanUnread());
      }
    } else {
      // this else branch was missing entirely in the pasted version
      if (mounted) {
        setState(() => _aktivitas = []);
        WidgetsBinding.instance.addPostFrameCallback(
            (_) => _notifikasiPerubahanUnread());
      }
    }
  }); // ← closes .listen(...)
}


  // ── Getters unread — dihitung dari _idSudahDibaca, bukan dari field
  //    sudahDibaca di dalam item (yang hanya di-set saat konstruksi).
  //    Ini memastikan badge selalu sinkron setelah tandai-baca. ─────────────────

  int get _belumDibacaPeringatan =>
      _peringatan.where((n) => !_idSudahDibaca.contains(n.id)).length;

  int get _belumDibacaAktivitas =>
      _aktivitas.where((n) => !_idSudahDibaca.contains(n.id)).length;

  // ── Tandai satu item dibaca ───────────────────────────────────────────────────

  void _tandaiDibaca(ItemNotifikasi item) {
    if (_idSudahDibaca.contains(item.id)) return; // sudah dibaca, skip
    setState(() => _idSudahDibaca.add(item.id));
    _simpanIdDibaca();
    // Kirim jumlah terbaru ke homepage
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _notifikasiPerubahanUnread());
  }

  // ── Tandai semua dibaca ───────────────────────────────────────────────────────

  void _tandaiSemuaDibaca() {
    setState(() {
      for (final n in _peringatan) _idSudahDibaca.add(n.id);
      for (final n in _aktivitas)  _idSudahDibaca.add(n.id);
    });
    _simpanIdDibaca();
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => _notifikasiPerubahanUnread());
  }

// ── Status keseluruhan sensor (bukan per-jenis) ───────────────────────────

    String _tentukanStatusSensor(double suhu, double humid) {
      final bahaya = suhu > 35.0 || suhu < 10.0 || humid > 80.0 || humid < 20.0;
      if (bahaya) return 'bahaya';

      final peringatan = suhu < 18.0 || suhu > 27.0 || humid < 40.0 || humid > 70.0;
      if (peringatan) return 'peringatan';

      return 'optimal';
    }

    String _judulStatusSensor(String status) {
      switch (status) {
        case 'bahaya':     return 'Kondisi Berbahaya';
        case 'peringatan': return 'Kondisi Tidak Ideal';
        default:           return 'Kondisi Kembali Optimal';
      }
    }

    String _pesanStatusSensor(String status, double suhu, double humid) {
      final suhuStr  = '${suhu.toStringAsFixed(1)}°C';
      final humidStr = '${humid.toStringAsFixed(1)}%';
      switch (status) {
        case 'bahaya':
          return 'Suhu $suhuStr & kelembapan $humidStr — kondisi berbahaya bagi tanaman!';
        case 'peringatan':
          return 'Suhu $suhuStr & kelembapan $humidStr — di luar rentang ideal.';
        default:
          return 'Suhu $suhuStr & kelembapan $humidStr — kembali dalam rentang ideal.';
      }
    }

      // ── Helper warna / ikon / label ───────────────────────────────────────────────

      Color _warnaKeparahan(TingkatKeparahan t) {
        switch (t) {
          case TingkatKeparahan.bahaya:     return AppTheme.danger;
          case TingkatKeparahan.peringatan: return AppTheme.warning;
          case TingkatKeparahan.optimal:    return AppTheme.success;
          case TingkatKeparahan.info:       return AppTheme.info;
        }
      }

      IconData _ikonKeparahan(TingkatKeparahan t) {
        switch (t) {
          case TingkatKeparahan.bahaya:     return Icons.dangerous_outlined;
          case TingkatKeparahan.peringatan: return Icons.warning_amber_outlined;
          case TingkatKeparahan.optimal:    return Icons.check_circle_outline;
          case TingkatKeparahan.info:       return Icons.info_outline;
        }
      }

      String _labelKeparahan(TingkatKeparahan t) {
        switch (t) {
          case TingkatKeparahan.bahaya:     return 'BAHAYA';
          case TingkatKeparahan.peringatan: return 'PERINGATAN';
          case TingkatKeparahan.optimal:    return 'OPTIMAL';
          case TingkatKeparahan.info:       return 'INFO';
        }
      }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final totalBelumDibaca = _belumDibacaPeringatan + _belumDibacaAktivitas;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, innerScrolled) => [
          SliverAppBar(
            expandedHeight: 150,
            pinned: true,
            forceElevated: innerScrolled,
            backgroundColor: AppTheme.primary,
            elevation: 0,
            automaticallyImplyLeading: false,
            actions: [
              if (totalBelumDibaca > 0)
                TextButton.icon(
                  onPressed: _tandaiSemuaDibaca,
                  icon: const Icon(Icons.done_all_rounded,
                      color: Colors.white, size: 16),
                  label: const Text('Baca Semua',
                      style: TextStyle(color: Colors.white, fontSize: 12)),
                ),
              const SizedBox(width: 4),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                color: AppTheme.primary,
                child: Stack(children: [
                  Positioned(
                    top: -30, right: -30,
                    child: Container(
                      width: 120, height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  // bottom: 58 = TabBar height (~48) + 10px gap
                  // keeps the title+pill always above the TabBar
                  Positioned(
                    bottom: 58, left: 20,
                    child: Row(children: [
                      const Icon(Icons.notifications_outlined,
                          color: Colors.white70, size: 26),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Notifikasi',
                              style: TextStyle(
                                color: Colors.white, fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              )),
                          if (totalBelumDibaca > 0)
                            Container(
                              margin: const EdgeInsets.only(top: 3),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.danger,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$totalBelumDibaca belum dibaca',
                                style: const TextStyle(
                                  color: Colors.white, fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
            bottom: TabBar(
              controller: _tabController,
              indicatorColor: Colors.white,
              indicatorWeight: 3,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white54,
              labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 13),
              tabs: [
                Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.thermostat_outlined, size: 15),
                  const SizedBox(width: 5),
                  const Text('Peringatan'),
                  if (_belumDibacaPeringatan > 0) ...[
                    const SizedBox(width: 6),
                    _badgeTab(_belumDibacaPeringatan),
                  ],
                ])),
                Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.power_settings_new_outlined, size: 15),
                  const SizedBox(width: 5),
                  const Text('Aktivitas'),
                  if (_belumDibacaAktivitas > 0) ...[
                    const SizedBox(width: 6),
                    _badgeTab(_belumDibacaAktivitas),
                  ],
                ])),
              ],
            ),
          ),
        ],
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(
                color: AppTheme.primary))
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildDaftar(
                    _peringatan,
                    ikonKosong:  Icons.notifications_off_outlined,
                    pesanKosong: 'Tidak ada peringatan',
                    subKosong:   'Semua pembacaan sensor dalam rentang ideal',
                  ),
                  _buildDaftar(
                    _aktivitas,
                    ikonKosong:  Icons.history_outlined,
                    pesanKosong: 'Belum ada aktivitas',
                    subKosong:   'Aktivasi perangkat akan muncul di sini',
                  ),
                ],
              ),
      ),
    );
  }

  Widget _badgeTab(int jumlah) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.danger,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text('$jumlah',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10, fontWeight: FontWeight.w800,
          )),
    );
  }

  // ── Daftar notifikasi ─────────────────────────────────────────────────────────

  Widget _buildDaftar(
    List<ItemNotifikasi> items, {
    required IconData ikonKosong,
    required String pesanKosong,
    required String subKosong,
  }) {
    if (items.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.border),
            ),
            child: Icon(ikonKosong,
                color: AppTheme.primary, size: 32),
          ),
          const SizedBox(height: 16),
          Text(pesanKosong,
              style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              )),
          const SizedBox(height: 6),
          Text(subKosong,
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textLight),
              textAlign: TextAlign.center),
        ]),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      itemBuilder: (ctx, i) {
        final item = items[i];
        // Selalu baca dari _idSudahDibaca (bukan field sudahDibaca di item)
        // agar status langsung berubah setelah tandai-baca tanpa perlu
        // rebuild seluruh list dari Firestore.
        final dibaca = _idSudahDibaca.contains(item.id);
        final warna  = _warnaKeparahan(item.tingkat);
        final ikon   = _ikonKeparahan(item.tingkat);
        final label  = _labelKeparahan(item.tingkat);

        return GestureDetector(
          onTap: () => _tandaiDibaca(item),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: dibaca
                  ? AppTheme.surface
                  : warna.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dibaca
                    ? AppTheme.border
                    : warna.withValues(alpha: 0.25),
                width: dibaca ? 1 : 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: dibaca
                      ? Colors.black.withValues(alpha: 0.03)
                      : warna.withValues(alpha: 0.07),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Ikon keparahan
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(
                      color: dibaca
                          ? AppTheme.inputBg
                          : warna.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: dibaca
                            ? AppTheme.border
                            : warna.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Icon(ikon,
                        color: dibaca ? AppTheme.textLight : warna,
                        size: 22),
                  ),
                  const SizedBox(width: 12),

                  // Konten
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(item.judul,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: dibaca
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                  color: dibaca
                                      ? AppTheme.textLight
                                      : AppTheme.textDark,
                                )),
                          ),
                          // Titik merah hanya untuk yang belum dibaca
                          if (!dibaca)
                            Container(
                              width: 7, height: 7,
                              decoration: BoxDecoration(
                                color: warna,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ]),
                        const SizedBox(height: 4),
                        Text(item.subjudul,
                            style: TextStyle(
                              fontSize: 12,
                              color: dibaca
                                  ? AppTheme.textLight.withValues(alpha: 0.7)
                                  : AppTheme.textMid,
                              height: 1.4,
                            )),
                        const SizedBox(height: 8),

                        // Waktu & label
                        Row(children: [
                          Icon(Icons.access_time_outlined,
                              size: 11,
                              color: AppTheme.textLight.withValues(alpha: 0.7)),
                          const SizedBox(width: 4),
                          Text(
                            AppUtils.formatWaktuRelatif(item.waktu),
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.textLight.withValues(alpha: 0.8),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: dibaca
                                  ? AppTheme.inputBg
                                  : warna.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: dibaca
                                    ? AppTheme.border
                                    : warna.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Text(label,
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: dibaca
                                      ? AppTheme.textLight
                                      : warna,
                                )),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// BadgeNotifikasi — widget badge homepage yang reaktif
//
// Pasang di homepage seperti ini:
//
//   int _unreadCount = 0;
//
//   // Di dalam navigasi ke NotificationsScreen:
//   NotificationsScreen(
//     onUnreadCountChanged: (n) => setState(() => _unreadCount = n),
//   )
//
//   // Di ikon notifikasi:
//   BadgeNotifikasi(jumlah: _unreadCount, child: Icon(Icons.notifications))
// ════════════════════════════════════════════════════════════════════════════════

class BadgeNotifikasi extends StatelessWidget {
  final int jumlah;
  final Widget child;

  const BadgeNotifikasi({
    Key? key,
    required this.jumlah,
    required this.child,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (jumlah <= 0) return child;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -4, right: -6,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (child, anim) =>
                ScaleTransition(scale: anim, child: child),
            child: Container(
              key: ValueKey(jumlah),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: AppTheme.danger,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Center(
                child: Text(
                  jumlah > 99 ? '99+' : '$jumlah',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}