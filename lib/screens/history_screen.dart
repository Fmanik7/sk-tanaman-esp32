// ===== lib/screens/history_screen.dart =====
import 'dart:async';
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({Key? key}) : super(key: key);

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {

  final DatabaseReference _database = AppDatabase.ref;
  
  StreamSubscription? _historySubscription;

  List<Map<String, dynamic>> _semuaRiwayat = [];
  List<Map<String, dynamic>> _terfilter    = [];
  bool _isLoading = true;

  final TextEditingController _searchController = TextEditingController();
  String _queryPencarian  = '';
  String _filterPerangkat = 'Semua';
  String _filterStatus    = 'Semua';
  DateTime? _tanggalMulai;
  DateTime? _tanggalAkhir;

  Map<String, int> _jumlahAktifHariIni = {
    'fan': 0, 'pump': 0, 'light': 0, 'fertilizer': 0,
  };

  final List<String> _opsiPerangkat = [
    'Semua', 'fan', 'pump', 'light', 'fertilizer'
  ];

  @override
  void initState() {
    super.initState();
    _mulaiDengarkan();
    _searchController.addListener(() {
      setState(() {
        _queryPencarian = _searchController.text.toLowerCase();
        _terapkanFilter();
      });
    });
  }

  @override
  void dispose() {
    _historySubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _mulaiDengarkan() {
    if (FirebaseAuth.instance.currentUser == null) return;
    _historySubscription = _database
        .child('history')
        .orderByChild('timestamp')
        .onValue
        .listen((event) {
      if (!mounted || FirebaseAuth.instance.currentUser == null) return;
      if (!event.snapshot.exists) {
        setState(() {
          _semuaRiwayat       = [];
          _jumlahAktifHariIni = {'fan': 0, 'pump': 0, 'light': 0, 'fertilizer': 0};
          _isLoading          = false;
          _terapkanFilter();
        });
        return;
      }

      final List<Map<String, dynamic>> items = [];
      final Map<String, int> jumlahAktif = {
        'fan': 0, 'pump': 0, 'light': 0, 'fertilizer': 0,
      };
      final now     = DateTime.now();
      final hariIni = DateTime(now.year, now.month, now.day);

      for (var child in event.snapshot.children) {
        final data   = Map<String, dynamic>.from(child.value as Map);
        final ts     = data['timestamp'] != null
            ? DateTime.fromMillisecondsSinceEpoch(data['timestamp'] as int)
            : null;
        final device = data['device'] ?? 'unknown';
        final status = data['status'] ?? false;
        items.add({
          'id': child.key, 'device': device, 'status': status,
          'action': data['action'] ?? '', 'timestamp': ts,
        });
        if (status && jumlahAktif.containsKey(device) &&
          ts != null && ts.isAfter(hariIni)) {
          jumlahAktif[device] = jumlahAktif[device]! + 1;
        }
      }
      // RTDB's orderByChild only sorts ascending — reverse for newest-first
      items.sort((a, b) =>
          (b['timestamp'] as DateTime? ?? DateTime(0))
              .compareTo(a['timestamp'] as DateTime? ?? DateTime(0)));

      setState(() {
        _semuaRiwayat       = items;
        _jumlahAktifHariIni = jumlahAktif;
        _isLoading          = false;
        _terapkanFilter();
      });
    });
  }

  void _terapkanFilter() {
    List<Map<String, dynamic>> hasil = List.from(_semuaRiwayat);
    if (_filterPerangkat != 'Semua') {
      hasil = hasil.where((h) => h['device'] == _filterPerangkat).toList();
    }
    if (_filterStatus != 'Semua') {
      final cariAktif = _filterStatus == 'Aktif';
      hasil = hasil.where((h) => h['status'] == cariAktif).toList();
    }
    if (_tanggalMulai != null) {
      hasil = hasil.where((h) {
        final ts = h['timestamp'] as DateTime?;
        return ts != null && ts.isAfter(_tanggalMulai!);
      }).toList();
    }
    if (_tanggalAkhir != null) {
      final akhir = DateTime(_tanggalAkhir!.year, _tanggalAkhir!.month,
          _tanggalAkhir!.day, 23, 59, 59);
      hasil = hasil.where((h) {
        final ts = h['timestamp'] as DateTime?;
        return ts != null && ts.isBefore(akhir);
      }).toList();
    }
    if (_queryPencarian.isNotEmpty) {
      hasil = hasil.where((h) {
        final nama   = AppUtils.infoPerangkat(h['device']).nama.toLowerCase();
        final action = (h['action'] ?? '').toLowerCase();
        return nama.contains(_queryPencarian) ||
            action.contains(_queryPencarian);
      }).toList();
    }
    _terfilter = hasil;
  }

  void _hapusFilter() {
    setState(() {
      _filterPerangkat = 'Semua';
      _filterStatus    = 'Semua';
      _tanggalMulai    = null;
      _tanggalAkhir    = null;
      _queryPencarian  = '';
      _searchController.clear();
      _terapkanFilter();
    });
  }

  bool get _adaFilter =>
      _filterPerangkat != 'Semua' || _filterStatus != 'Semua' ||
      _tanggalMulai != null || _tanggalAkhir != null ||
      _queryPencarian.isNotEmpty;

  Future<void> _pilihRentangTanggal() async {
    final dipilih = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: _tanggalMulai != null && _tanggalAkhir != null
          ? DateTimeRange(start: _tanggalMulai!, end: _tanggalAkhir!)
          : null,
      builder: (context, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppTheme.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (dipilih != null) {
      setState(() {
        _tanggalMulai = dipilih.start;
        _tanggalAkhir = dipilih.end;
        _terapkanFilter();
      });
    }
  }

  void _eksporRiwayat() {
    final buffer = StringBuffer();
    buffer.writeln('Taman Pintar — Ekspor Riwayat');
    buffer.writeln('Dibuat: ${DateTime.now()}');
    buffer.writeln('─' * 40);
    buffer.writeln('Perangkat,Status,Aksi,Waktu');
    for (var item in _terfilter) {
      final ts  = item['timestamp'] as DateTime?;
      buffer.writeln(
        '${AppUtils.infoPerangkat(item['device']).nama},'
        '${item['status'] ? 'AKTIF' : 'MATI'},'
        '${item['action']},'
        '${AppUtils.formatWaktuLengkap(ts)}',
      );
    }
    Clipboard.setData(ClipboardData(text: buffer.toString()));
    AppUtils.tampilkanSnackbar(
        context, 'Riwayat disalin ke clipboard!', isError: false);
  }

  String _perangkatTersering() {
    if (_jumlahAktifHariIni.values.every((v) => v == 0)) return 'Tidak ada';
    final entry = _jumlahAktifHariIni.entries
        .reduce((a, b) => a.value >= b.value ? a : b);
    return AppUtils.infoPerangkat(entry.key).nama;
  }

  @override
  Widget build(BuildContext context) {
    final totalHariIni =
        _jumlahAktifHariIni.values.fold(0, (a, b) => a + b);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          // App Bar
          SliverAppBar(
            expandedHeight: 120,
            pinned: true,
            backgroundColor: AppTheme.primary,
            elevation: 0,
            automaticallyImplyLeading: false,
            actions: [
              if (_adaFilter)
                IconButton(
                  tooltip: 'Hapus filter',
                  icon: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(Icons.filter_alt_off_outlined,
                        color: Colors.white, size: 16),
                  ),
                  onPressed: _hapusFilter,
                ),
              IconButton(
                tooltip: 'Ekspor ke clipboard',
                icon: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.upload_outlined,
                      color: Colors.white, size: 16),
                ),
                onPressed: _terfilter.isEmpty ? null : _eksporRiwayat,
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
                  const Positioned(
                    bottom: 20, left: 20,
                    child: Row(children: [
                      Icon(Icons.history_outlined,
                          color: Colors.white70, size: 26),
                      SizedBox(width: 10),
                      Text('Riwayat Aktivitas',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          )),
                    ]),
                  ),
                ]),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Column(children: [
              // Banner ringkasan
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(children: [
                  const Row(children: [
                    Icon(Icons.today_outlined,
                        color: Colors.white70, size: 15),
                    SizedBox(width: 6),
                    Text('Ringkasan Hari Ini',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13, fontWeight: FontWeight.w700,
                        )),
                  ]),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _chipStat(Icons.bolt_outlined,
                          '$totalHariIni', 'Aktivasi'),
                      Container(
                          width: 1, height: 36,
                          color: Colors.white.withValues(alpha: 0.20)),
                      _chipStat(Icons.star_outline_rounded,
                          _perangkatTersering(), 'Tersering'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(children: [
                    _barMini('Kipas',  _jumlahAktifHariIni['fan']!,   AppTheme.fanColor),
                    const SizedBox(width: 8),
                    _barMini('Lampu',  _jumlahAktifHariIni['light']!,  AppTheme.lightColor),
                    const SizedBox(width: 8),
                    _barMini('Pompa',  _jumlahAktifHariIni['pump']!,   AppTheme.pumpColor),
                    const SizedBox(width: 8),
                    _barMini('Pupuk',  _jumlahAktifHariIni['fertilizer']!, AppTheme.fertilizerColor),
                  ]),
                ]),
              ),

              // Kolom pencarian
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Cari perangkat atau aksi...',
                    hintStyle: const TextStyle(
                        color: AppTheme.textLight, fontSize: 14),
                    prefixIcon: const Icon(Icons.search_outlined,
                        color: AppTheme.textLight, size: 20),
                    suffixIcon: _queryPencarian.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_outlined,
                                color: AppTheme.textLight, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {
                                _queryPencarian = '';
                                _terapkanFilter();
                              });
                            })
                        : null,
                    filled:    true,
                    fillColor: AppTheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppTheme.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                          color: AppTheme.primary, width: 1.5),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Chip filter
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  _chipFilter(
                    label: _tanggalMulai != null && _tanggalAkhir != null
                        ? '${_tanggalMulai!.day}/${_tanggalMulai!.month}'
                            ' – ${_tanggalAkhir!.day}/${_tanggalAkhir!.month}'
                        : 'Tanggal',
                    icon:  Icons.calendar_month_outlined,
                    aktif: _tanggalMulai != null,
                    onTap: _pilihRentangTanggal,
                  ),
                  const SizedBox(width: 8),
                  ..._opsiPerangkat.map((d) {
                    final info  = d == 'Semua' ? null : AppUtils.infoPerangkat(d);
                    final aktif = _filterPerangkat == d && d != 'Semua';
                    final warna = d == 'Semua'
                        ? AppTheme.primary
                        : info!.warna;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _chipFilter(
                        label: d == 'Semua' ? 'Semua' : info!.nama,
                        icon:  d == 'Semua'
                            ? Icons.devices_outlined
                            : info!.ikon,
                        aktif: aktif,
                        warna: warna,
                        onTap: () => setState(() {
                          _filterPerangkat = d;
                          _terapkanFilter();
                        }),
                      ),
                    );
                  }),
                  _chipFilter(
                    label: 'Aktif', icon: Icons.toggle_on_outlined,
                    aktif: _filterStatus == 'Aktif', warna: AppTheme.success,
                    onTap: () => setState(() {
                      _filterStatus =
                          _filterStatus == 'Aktif' ? 'Semua' : 'Aktif';
                      _terapkanFilter();
                    }),
                  ),
                  const SizedBox(width: 8),
                  _chipFilter(
                    label: 'Mati', icon: Icons.toggle_off_outlined,
                    aktif: _filterStatus == 'Mati', warna: AppTheme.danger,
                    onTap: () => setState(() {
                      _filterStatus =
                          _filterStatus == 'Mati' ? 'Semua' : 'Mati';
                      _terapkanFilter();
                    }),
                  ),
                ]),
              ),
              const SizedBox(height: 10),

              // Jumlah hasil
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${_terfilter.length} hasil',
                        style: const TextStyle(
                          fontSize: 13, color: AppTheme.textLight,
                          fontWeight: FontWeight.w600,
                        )),
                    if (_adaFilter)
                      GestureDetector(
                        onTap: _hapusFilter,
                        child: const Text('Hapus filter',
                            style: TextStyle(
                              fontSize: 12, color: AppTheme.primary,
                              fontWeight: FontWeight.w600,
                            )),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ]),
          ),

          // Daftar riwayat
          if (_isLoading)
            const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator(
                    color: AppTheme.primary)))
          else if (_terfilter.isEmpty)
            SliverFillRemaining(child: _buildKosong())
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) {
                    final item   = _terfilter[i];
                    final status = item['status'] as bool;
                    final ts     = item['timestamp'] as DateTime?;
                    final info   = AppUtils.infoPerangkat(item['device']);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        leading: Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(
                            color: info.warna.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: info.warna.withValues(alpha: 0.20)),
                          ),
                          child: Icon(info.ikon,
                              color: info.warna, size: 20),
                        ),
                        title: Row(children: [
                          Text(info.nama,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14, color: AppTheme.textDark,
                              )),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: (status
                                      ? AppTheme.success
                                      : AppTheme.danger)
                                  .withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: (status
                                        ? AppTheme.success
                                        : AppTheme.danger)
                                    .withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  status
                                      ? Icons.power_rounded
                                      : Icons.power_off_rounded,
                                  size: 10,
                                  color: status
                                      ? AppTheme.success
                                      : AppTheme.danger,
                                ),
                                const SizedBox(width: 3),
                                Text(status ? 'AKTIF' : 'MATI',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: status
                                          ? AppTheme.success
                                          : AppTheme.danger,
                                    )),
                              ],
                            ),
                          ),
                        ]),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(children: [
                            const Icon(Icons.access_time_outlined,
                                size: 11, color: AppTheme.textLight),
                            const SizedBox(width: 4),
                            Text(
                              AppUtils.formatWaktuRelatif(ts),
                              style: const TextStyle(
                                fontSize: 11, color: AppTheme.textLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text('·',
                                style: TextStyle(color: AppTheme.border)),
                            const SizedBox(width: 6),
                            Text(
                              AppUtils.formatWaktuLengkap(ts),
                              style: const TextStyle(
                                  fontSize: 11, color: AppTheme.textLight),
                            ),
                          ]),
                        ),
                      ),
                    );
                  },
                  childCount: _terfilter.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKosong() {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(
            color: AppTheme.primarySoft,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.border),
          ),
          child: const Icon(Icons.history_outlined,
              color: AppTheme.primary, size: 32),
        ),
        const SizedBox(height: 16),
        Text(
          _adaFilter ? 'Tidak ada hasil' : 'Belum ada riwayat',
          style: const TextStyle(
            fontSize: 17, fontWeight: FontWeight.w700,
            color: AppTheme.textDark,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _adaFilter
              ? 'Coba ubah atau hapus filter Anda'
              : 'Aktivitas perangkat akan muncul di sini',
          style: const TextStyle(fontSize: 13, color: AppTheme.textLight),
          textAlign: TextAlign.center,
        ),
        if (_adaFilter) ...[
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _hapusFilter,
            icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
            label: const Text('Hapus Filter'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ]),
    );
  }

  Widget _chipStat(IconData icon, String nilai, String label) {
    return Column(children: [
      Icon(icon, color: Colors.white70, size: 20),
      const SizedBox(height: 4),
      Text(nilai,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 14, fontWeight: FontWeight.w800)),
      Text(label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 10,
          )),
    ]);
  }

  Widget _barMini(String label, int jumlah, Color warna) {
    final maks = _jumlahAktifHariIni.values.isEmpty
        ? 1
        : _jumlahAktifHariIni.values.reduce((a, b) => a > b ? a : b);
    final pct = maks > 0 ? jumlah / maks : 0.0;
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.70),
              fontSize: 9, fontWeight: FontWeight.w600,
            )),
        const SizedBox(height: 4),
        Stack(children: [
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          FractionallySizedBox(
            widthFactor: pct,
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: warna,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 2),
        Text('${jumlah}x',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 9, fontWeight: FontWeight.w700,
            )),
      ]),
    );
  }

  Widget _chipFilter({
    required String label,
    required IconData icon,
    required bool aktif,
    Color warna = AppTheme.primary,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: aktif ? warna : AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: aktif ? warna : AppTheme.border,
            width: aktif ? 1.5 : 1,
          ),
          boxShadow: aktif
              ? [
                  BoxShadow(
                    color: warna.withValues(alpha: 0.20),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  )
                ]
              : [],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon,
              size: 13, color: aktif ? Colors.white : warna),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600,
                color: aktif ? Colors.white : AppTheme.textMid,
              )),
        ]),
      ),
    );
  }
}