// ===== lib/screens/analytics_screen.dart =====
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_iot_app/utils/app_utils.dart';

// ════════════════════════════════════════════════════════════════════════════════
// AnalyticsScreen
// ════════════════════════════════════════════════════════════════════════════════

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({Key? key}) : super(key: key);

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {

  final DatabaseReference _database = AppDatabase.ref;

  double suhuTerkini     = 28.5;
  double humidTerkini    = 65.0;
  List<DataSensor> dataSuhu  = [];
  List<DataSensor> dataHumid = [];
  bool sedangMuat        = true;
  DateTime? _terakhirDiperbarui;

  StreamSubscription? _subSensorLive;
  StreamSubscription? _subDataHistoris;
  final ScrollController _scrollCtrl = ScrollController();

  // ── Rentang bebas: berapa jam ke belakang dari sekarang ───────────────────
  // Nilai dalam jam (double), antara 1 dan 24
  // Interval grafik selalu 5 menit → jumlahInterval = (durasiJam * 60) / 5
  static const double _minJam  = 1.0;
  static const double _maxJam  = 24.0;
  double _durasiJam = 1.0;          // default: 1 jam terakhir

  // ── Mode Tanggal Lain ─────────────────────────────────────────────────────
  // false = Hari Ini (mundur dari now), true = tanggal tertentu di masa lalu
  bool _modeTanggalLain = false;
  DateTime _tanggalDipilih = DateTime.now(); // hanya tanggal, jam diabaikan

  // Controller teks untuk input manual jam
  late TextEditingController _inputJamCtrl;

  @override
  void initState() {
    super.initState();
    _inputJamCtrl = TextEditingController(text: _durasiJam.toStringAsFixed(0));
    _muatSensorLive();
    _muatDataHistoris();
  }

  @override
  void dispose() {
    _subSensorLive?.cancel();
    _subDataHistoris?.cancel();
    _scrollCtrl.dispose();
    _inputJamCtrl.dispose();
    super.dispose();
  }

  // ── Hitung batas waktu berdasarkan mode ──────────────────────────────────
  // Mode Hari Ini: mundur _durasiJam dari sekarang
  // Mode Tanggal Lain: mulai dari jam 00:00 tanggal dipilih + durasi,
  //                    dibatasi tidak melampaui 23:59 hari itu
  DateTime get _waktuMulai {
    if (_modeTanggalLain) {
      return DateTime(
        _tanggalDipilih.year,
        _tanggalDipilih.month,
        _tanggalDipilih.day,
        0, 0,
      );
    }
    return DateTime.now().subtract(Duration(minutes: (_durasiJam * 60).round()));
  }

  DateTime get _waktuAkhir {
    if (_modeTanggalLain) {
      final akhirHari = DateTime(
        _tanggalDipilih.year,
        _tanggalDipilih.month,
        _tanggalDipilih.day,
        23, 59, 59,
      );
      final akhirDurasi = _waktuMulai.add(
          Duration(minutes: (_durasiJam * 60).round()));
      // Pilih yang lebih awal: akhir durasi vs akhir hari
      return akhirDurasi.isBefore(akhirHari) ? akhirDurasi : akhirHari;
    }
    return DateTime.now();
  }

  // Jumlah titik data (interval 5 menit)
  int get _jumlahInterval => (_durasiJam * 60 / 5).round().clamp(1, 288);

  // ── Data loading ──────────────────────────────────────────────────────────────

  void _muatSensorLive() {
    _subSensorLive?.cancel();
    if (FirebaseAuth.instance.currentUser == null) return;
    _subSensorLive = _database.child('sensors/current').onValue.listen((event) {
      final data = event.snapshot.value as Map?;
      if (event.snapshot.exists && data != null && mounted &&
        FirebaseAuth.instance.currentUser != null) {
      setState(() {
        suhuTerkini  = ((data['temperature'] as num?) ?? 28.5).toDouble();
        humidTerkini = ((data['humidity']    as num?) ?? 65.0).toDouble();
        });
      }
    });
  }
  
  void _muatDataHistoris() {
    if (FirebaseAuth.instance.currentUser == null) return;
      _subDataHistoris?.cancel();
      setState(() => sedangMuat = true);
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut);
      }

      final titikAwal  = _waktuMulai;
      final titikAkhir = _waktuAkhir;

      _subDataHistoris = _database
          .child('sensor_history')
          .orderByChild('timestamp')
          .startAt(titikAwal.millisecondsSinceEpoch)
          .endAt(titikAkhir.millisecondsSinceEpoch)
          .onValue
          .listen((event) {
        if (!mounted || FirebaseAuth.instance.currentUser == null) return;

        if (!event.snapshot.exists) {
          dataSuhu  = [];
          dataHumid = [];
        } else {
          List<DataSensor> td = [], hd = [];
          for (var entry in event.snapshot.children) {
            final d  = entry.value as Map;
            final ts = DateTime.fromMillisecondsSinceEpoch(d['timestamp'] as int);
            td.add(DataSensor(
                waktu: ts, nilai: ((d['temperature'] as num?) ?? 25.0).toDouble()));
            hd.add(DataSensor(
                waktu: ts, nilai: ((d['humidity'] as num?) ?? 60.0).toDouble()));
          }
          dataSuhu  = _kelompokkan5Menit(td);
          dataHumid = _kelompokkan5Menit(hd);
        }

        setState(() {
          sedangMuat          = false;
          _terakhirDiperbarui = DateTime.now();
        });
      }, onError: (_) {
        if (mounted) {
          setState(() {
            dataSuhu = []; dataHumid = [];
            sedangMuat = false;
          });
        }
      });
    }
      

  // ── Selalu bucket 5 menit ─────────────────────────────────────────────────
  List<DataSensor> _kelompokkan5Menit(List<DataSensor> raw) {
    const menitBucket = 5;
    final Map<DateTime, List<double>> g = {};
    for (var d in raw) {
      final bucket = (d.waktu.minute ~/ menitBucket) * menitBucket;
      final k = DateTime(
          d.waktu.year, d.waktu.month, d.waktu.day,
          d.waktu.hour, bucket);
      g.putIfAbsent(k, () => []).add(d.nilai);
    }
    return (g.entries.map((e) {
      final avg = e.value.reduce((a, b) => a + b) / e.value.length;
      return DataSensor(waktu: e.key, nilai: avg);
    }).toList()
      ..sort((a, b) => a.waktu.compareTo(b.waktu)));
  }

  String _formatDiperbarui(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    return '${diff.inHours} jam lalu';
  }

  // Titik terakhir grafik = nilai sensor live (hanya saat bukan custom)
  List<DataSensor> _dataDenganNilaiLive(
      List<DataSensor> data, double nilaiLive) {
    if (data.isEmpty) return data;
    final hasil = List<DataSensor>.from(data);
    hasil[hasil.length - 1] =
        DataSensor(waktu: DateTime.now(), nilai: nilaiLive);
    return hasil;
  }

  // ── Terapkan perubahan durasi ─────────────────────────────────────────────
  void _terapkanDurasi(double jam) {
    final clamped = jam.clamp(_minJam, _maxJam);
    setState(() {
      _durasiJam = clamped;
      _inputJamCtrl.text = clamped % 1 == 0
          ? clamped.toInt().toString()
          : clamped.toStringAsFixed(1);
    });
    _muatDataHistoris();
  }

  // ── Buka date picker untuk mode Tanggal Lain ──────────────────────────────
  Future<void> _pilihTanggalLain() async {
    final now    = DateTime.now();
    final kemarin = now.subtract(const Duration(days: 1));
    final terpilih = await showDatePicker(
      context: context,
      initialDate: _modeTanggalLain ? _tanggalDipilih : kemarin,
      firstDate: DateTime(2024, 1, 1),
      lastDate: kemarin,   // tidak boleh hari ini — gunakan mode Hari Ini
      helpText: 'Pilih Tanggal',
      builder: (ctx, child) => Theme(
        data: ThemeData.light().copyWith(
          colorScheme: const ColorScheme.light(
            primary: AppTheme.primary,
            onPrimary: Colors.white,
            surface: AppTheme.surface,
            onSurface: AppTheme.textDark,
          ),
        ),
        child: child!,
      ),
    );
    if (terpilih == null || !mounted) return;
    setState(() {
      _modeTanggalLain = true;
      _tanggalDipilih  = terpilih;
    });
    _muatDataHistoris();
  }

  // Reset ke mode Hari Ini
  void _resetKeHariIni() {
    setState(() {
      _modeTanggalLain = false;
      _tanggalDipilih  = DateTime.now();
    });
    _muatDataHistoris();
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        controller: _scrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [

          // App Bar
          SliverAppBar(
            expandedHeight: 140,
            pinned: true,
            backgroundColor: AppTheme.primary,
            elevation: 0,
            automaticallyImplyLeading: false,
            actions: [
              IconButton(
                tooltip: 'Muat ulang',
                icon: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.refresh_outlined,
                      color: Colors.white, size: 18),
                ),
                onPressed: _muatDataHistoris,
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
                      width: 130, height: 130,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -20, left: 80,
                    child: Container(
                      width: 90, height: 90,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.04),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 20, left: 20,
                    child: Row(children: [
                      const Icon(Icons.bar_chart_outlined,
                          color: Colors.white70, size: 28),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Analitik',
                              style: TextStyle(
                                color: Colors.white, fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              )),
                          Row(children: [
                            Container(
                              width: 6, height: 6,
                              margin: const EdgeInsets.only(right: 5),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.greenAccent,
                              ),
                            ),
                            Text('Pemantauan langsung',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 12,
                                )),
                          ]),
                        ],
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),

          // Konten
          SliverToBoxAdapter(
            child: sedangMuat
                ? SizedBox(
                    height: 400,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 56, height: 56,
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppTheme.border),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 16,
                                ),
                              ],
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(
                                color: AppTheme.primary, strokeWidth: 2.5),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text('Memuat data...',
                              style: TextStyle(
                                color: AppTheme.textLight, fontSize: 13,
                                fontWeight: FontWeight.w500,
                              )),
                        ],
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // ── Status Terkini (arc gauge) ────────────────────────
                        PanelStatusSensor(
                            suhu: suhuTerkini, humid: humidTerkini),
                        const SizedBox(height: 20),

                        // ── Pemilih rentang bebas ─────────────────────────────
                        _buildPemilihRentang(),
                        const SizedBox(height: 20),

                        // ── Grafik Sensor ─────────────────────────────────────
                        _headerSeksi(Icons.show_chart_outlined, 'Grafik Sensor'),
                        const SizedBox(height: 14),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                          child: GrafikGarisInteraktif(
                            judul: 'Suhu',
                            subjudul: _labelSubjudulGrafik(),
                            data: _modeTanggalLain
                                ? dataSuhu
                                : _dataDenganNilaiLive(dataSuhu, suhuTerkini),
                            warnaGaris: AppTheme.chartTemp,
                            minNilai: 0, maxNilai: 50,
                            satuan: '°C', jumlahTick: 6,
                            optimalMin: 18, optimalMax: 27,
                            labelOptimal: 'Ideal untuk tanaman',
                          ),
                        ),
                        const SizedBox(height: 16),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                          child: GrafikGarisInteraktif(
                            judul: 'Kelembapan',
                            subjudul: _labelSubjudulGrafik(),
                            data: _modeTanggalLain
                                ? dataHumid
                                : _dataDenganNilaiLive(dataHumid, humidTerkini),
                            warnaGaris: AppTheme.chartHumid,
                            minNilai: 20, maxNilai: 90,
                            satuan: '%', jumlahTick: 8,
                            optimalMin: 40, optimalMax: 70,
                            labelOptimal: 'Ideal untuk tanaman',
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Rentang Harian
                        _headerSeksi(
                            Icons.trending_up_outlined, 'Rentang Harian'),
                        const SizedBox(height: 14),
                        _buildRentangHarian(),
                        const SizedBox(height: 24),

                        // Garis Waktu Kondisi
                        _headerSeksi(
                            Icons.timeline_outlined, 'Garis Waktu Kondisi'),
                        const SizedBox(height: 14),
                        _buildGarisWaktuKondisi(),
                        const SizedBox(height: 24),

                        // Kesehatan Sensor
                        _headerSeksi(
                            Icons.health_and_safety_outlined,
                            'Kesehatan Sensor'),
                        const SizedBox(height: 14),
                        _buildKartuKesehatanSensor(),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Label subjudul grafik ─────────────────────────────────────────────────

  String _labelSubjudulGrafik() {
    final jam   = _durasiJam;
    final jamLabel = jam % 1 == 0 ? '${jam.toInt()} Jam' : '${jam.toStringAsFixed(1)} Jam';
    if (_modeTanggalLain) {
      final tgl = _tanggalDipilih;
      final tglStr =
          '${tgl.day.toString().padLeft(2,'0')}/'
          '${tgl.month.toString().padLeft(2,'0')}/${tgl.year}';
      return '$tglStr · $jamLabel · Interval 5 menit · DHT11';
    }
    return '$jamLabel terakhir · Interval 5 menit · DHT11';
  }

  // ════════════════════════════════════════════════════════════════════════════
  // Widget Pemilih Rentang Bebas
  // ════════════════════════════════════════════════════════════════════════════

  Widget _buildPemilihRentang() {
    final jam      = _durasiJam;
    final jamLabel = jam % 1 == 0
        ? '${jam.toInt()} Jam'
        : '${jam.toStringAsFixed(1)} Jam';
    final fmtWaktu = (DateTime t) =>
        '${t.day.toString().padLeft(2,'0')}/'
        '${t.month.toString().padLeft(2,'0')}/${t.year}  '
        '${t.hour.toString().padLeft(2,'0')}:'
        '${t.minute.toString().padLeft(2,'0')}';
    final tgl      = _tanggalDipilih;
    final tglStr   =
        '${tgl.day.toString().padLeft(2,'0')} '
        '${_namaBulan(tgl.month)} ${tgl.year}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12, offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Judul + badge interval ────────────────────────────────────────────
        Row(children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.tune_outlined,
                color: AppTheme.primary, size: 16),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Rentang Waktu',
                    style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700,
                      color: AppTheme.textDark,
                    )),
                Text('Interval grafik selalu 5 menit',
                    style: TextStyle(
                        fontSize: 10, color: AppTheme.textLight)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.primarySoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
            ),
            child: Text(
              '$_jumlahInterval titik',
              style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 14),

        // ── Tab: Hari Ini | Tanggal Lain ─────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: AppTheme.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(children: [
            Expanded(child: _tabMode(
              label: 'Hari Ini',
              ikon: Icons.today_outlined,
              aktif: !_modeTanggalLain,
              onTap: () {
                if (_modeTanggalLain) _resetKeHariIni();
              },
            )),
            Container(width: 1, height: 38, color: AppTheme.border),
            Expanded(child: _tabMode(
              label: 'Tanggal Lain',
              ikon: Icons.calendar_month_outlined,
              aktif: _modeTanggalLain,
              onTap: _pilihTanggalLain,
            )),
          ]),
        ),
        const SizedBox(height: 14),

        // ── Baris pemilih tanggal (hanya tampil di mode Tanggal Lain) ─────────
        if (_modeTanggalLain) ...[
          GestureDetector(
            onTap: _pilihTanggalLain,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.30)),
              ),
              child: Row(children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(Icons.calendar_today_outlined,
                      color: AppTheme.primary, size: 17),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tanggal dipilih',
                          style: TextStyle(
                            fontSize: 10, color: AppTheme.primary,
                            fontWeight: FontWeight.w500,
                          )),
                      const SizedBox(height: 2),
                      Text(tglStr,
                          style: const TextStyle(
                            fontSize: 15, color: AppTheme.primary,
                            fontWeight: FontWeight.w800,
                          )),
                    ],
                  ),
                ),
                const Icon(Icons.edit_calendar_outlined,
                    size: 16, color: AppTheme.primary),
              ]),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // ── Slider + tombol ─/+ ───────────────────────────────────────────────
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          _tombolStep(
            ikon: Icons.remove_rounded,
            onTap: () {
              final baru = (_durasiJam - 1).clamp(_minJam, _maxJam);
              _terapkanDurasi(baru);
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppTheme.primary,
                inactiveTrackColor: AppTheme.border,
                thumbColor: AppTheme.primary,
                overlayColor: AppTheme.primary.withValues(alpha: 0.12),
                trackHeight: 5.0,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 10),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 20),
              ),
              child: Slider(
                value: _durasiJam.clamp(_minJam, _maxJam),
                min: _minJam,
                max: _maxJam,
                divisions: ((_maxJam - _minJam) / 0.5).round(),
                onChanged: (v) {
                  setState(() {
                    _durasiJam = v;
                    _inputJamCtrl.text = v % 1 == 0
                        ? v.toInt().toString()
                        : v.toStringAsFixed(1);
                  });
                },
                onChangeEnd: (v) => _terapkanDurasi(v),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _tombolStep(
            ikon: Icons.add_rounded,
            onTap: () {
              final baru = (_durasiJam + 1).clamp(_minJam, _maxJam);
              _terapkanDurasi(baru);
            },
          ),
        ]),

        // ── Input manual + label maks ─────────────────────────────────────────
        const SizedBox(height: 10),
        Row(children: [
          const Text('Durasi:',
              style: TextStyle(
                fontSize: 12, color: AppTheme.textLight,
                fontWeight: FontWeight.w500,
              )),
          const SizedBox(width: 8),
          SizedBox(
            width: 60, height: 34,
            child: TextField(
              controller: _inputJamCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 8),
                filled: true,
                fillColor: AppTheme.inputBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: AppTheme.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: const BorderSide(
                      color: AppTheme.primary, width: 1.5),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: AppTheme.border),
                ),
              ),
              onTap: () {},
              onSubmitted: (val) {
                final parsed = double.tryParse(val);
                if (parsed != null) _terapkanDurasi(parsed);
              },
              onEditingComplete: () {
                final parsed = double.tryParse(_inputJamCtrl.text);
                if (parsed != null) _terapkanDurasi(parsed);
                FocusScope.of(context).unfocus();
              },
            ),
          ),
          const SizedBox(width: 6),
          const Text('jam',
              style: TextStyle(
                fontSize: 12, color: AppTheme.textLight,
                fontWeight: FontWeight.w500,
              )),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _durasiJam >= _maxJam
                  ? AppTheme.warning.withValues(alpha: 0.10)
                  : AppTheme.inputBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _durasiJam >= _maxJam
                    ? AppTheme.warning.withValues(alpha: 0.30)
                    : AppTheme.border,
              ),
            ),
            child: Text(
              'Maks. 24 jam',
              style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w600,
                color: _durasiJam >= _maxJam
                    ? AppTheme.warning
                    : AppTheme.textLight,
              ),
            ),
          ),
        ]),

        // ── Preset cepat ──────────────────────────────────────────────────────
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [1, 2, 3, 4, 6, 8, 12, 24].map((j) {
              final dipilih = _durasiJam == j.toDouble();
              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _terapkanDurasi(j.toDouble());
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 13, vertical: 6),
                    decoration: BoxDecoration(
                      color: dipilih ? AppTheme.primary : AppTheme.inputBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: dipilih ? AppTheme.primary : AppTheme.border,
                      ),
                      boxShadow: dipilih
                          ? [BoxShadow(
                              color: AppTheme.primary.withValues(alpha: 0.25),
                              blurRadius: 6,
                              offset: const Offset(0, 2))]
                          : [],
                    ),
                    child: Text(
                      '${j}j',
                      style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700,
                        color: dipilih ? Colors.white : AppTheme.textLight,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),

        // ── Info bar bawah: rentang waktu aktif ───────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppTheme.primarySoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(children: [
            Icon(
              _modeTanggalLain
                  ? Icons.history_outlined
                  : Icons.access_time_outlined,
              size: 13, color: AppTheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(
                    fontSize: 11, color: AppTheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  children: [
                    const TextSpan(text: 'Menampilkan '),
                    TextSpan(
                      text: jamLabel,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const TextSpan(text: '  ·  '),
                    TextSpan(text: fmtWaktu(_waktuMulai)),
                    const TextSpan(text: ' – '),
                    TextSpan(text: fmtWaktu(_waktuAkhir)),
                  ],
                ),
              ),
            ),
            if (!_modeTanggalLain && _terakhirDiperbarui != null) ...[
              const SizedBox(width: 8),
              Text(
                _formatDiperbarui(_terakhirDiperbarui!),
                style: const TextStyle(
                  fontSize: 10, color: AppTheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (_modeTanggalLain) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _resetKeHariIni,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('Reset',
                      style: TextStyle(
                        fontSize: 10, color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                      )),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  // Tab Hari Ini / Tanggal Lain
  Widget _tabMode({
    required String label,
    required IconData ikon,
    required bool aktif,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: aktif ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(ikon,
              size: 14,
              color: aktif ? Colors.white : AppTheme.textLight),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700,
                color: aktif ? Colors.white : AppTheme.textLight,
              )),
        ]),
      ),
    );
  }

  // Helper: nama bulan singkat
  String _namaBulan(int bulan) {
    const nama = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    return nama[bulan];
  }

  // Tombol + / - kecil
  Widget _tombolStep({required IconData ikon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32, height: 32,
        decoration: BoxDecoration(
          color: AppTheme.inputBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppTheme.border),
        ),
        child: Icon(ikon, size: 18, color: AppTheme.primary),
      ),
    );
  }

  // ── Widget pembantu ───────────────────────────────────────────────────────────

  Widget _headerSeksi(IconData ikon, String label) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.primarySoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ikon, color: AppTheme.primary, size: 14),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              )),
        ]),
      ),
    ]);
  }

  Widget _buildRentangHarian() {
    final now     = DateTime.now();
    final hariIni = DateTime(now.year, now.month, now.day);
    final hs      = dataSuhu.where((d) => d.waktu.isAfter(hariIni)).toList();
    final hh      = dataHumid.where((d) => d.waktu.isAfter(hariIni)).toList();
    final suhuMin  = hs.isEmpty ? suhuTerkini  : hs.map((e) => e.nilai).reduce(math.min);
    final suhuMax  = hs.isEmpty ? suhuTerkini  : hs.map((e) => e.nilai).reduce(math.max);
    final humidMin = hh.isEmpty ? humidTerkini : hh.map((e) => e.nilai).reduce(math.min);
    final humidMax = hh.isEmpty ? humidTerkini : hh.map((e) => e.nilai).reduce(math.max);

    return Row(children: [
      Expanded(child: _kartuMinMax(
        ikon: Icons.thermostat_outlined, judul: 'Suhu',
        min: suhuMin, max: suhuMax, satuan: '°C',
        optMin: 18, optMax: 27, warna: AppTheme.chartTemp,
      )),
      const SizedBox(width: 12),
      Expanded(child: _kartuMinMax(
        ikon: Icons.air_outlined, judul: 'Kelembapan',
        min: humidMin, max: humidMax, satuan: '%',
        optMin: 40, optMax: 70, warna: AppTheme.chartHumid,
      )),
    ]);
  }

  Widget _kartuMinMax({
    required IconData ikon, required String judul,
    required double min, required double max, required String satuan,
    required double optMin, required double optMax, required Color warna,
  }) {
    final minOk = min >= optMin;
    final maxOk = max <= optMax;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12, offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ikon, size: 18, color: warna),
          const SizedBox(width: 8),
          Text(judul,
              style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              )),
        ]),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Icon(Icons.arrow_downward_rounded,
                size: 13,
                color: minOk ? AppTheme.success : AppTheme.warning),
            const SizedBox(width: 4),
            const Text('Min',
                style: TextStyle(fontSize: 11, color: AppTheme.textLight)),
          ]),
          Text('${min.toStringAsFixed(1)}$satuan',
              style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800,
                color: minOk ? AppTheme.success : AppTheme.warning,
              )),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Icon(Icons.arrow_upward_rounded,
                size: 13,
                color: maxOk ? AppTheme.success : AppTheme.danger),
            const SizedBox(width: 4),
            const Text('Maks',
                style: TextStyle(fontSize: 11, color: AppTheme.textLight)),
          ]),
          Text('${max.toStringAsFixed(1)}$satuan',
              style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800,
                color: maxOk ? AppTheme.success : AppTheme.danger,
              )),
        ]),
        const SizedBox(height: 10),
        Stack(children: [
          Container(
            height: 5,
            decoration: BoxDecoration(
              color: AppTheme.inputBg,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          FractionallySizedBox(
            widthFactor: ((max - min) / (optMax * 1.5)).clamp(0.0, 1.0),
            child: Container(
              height: 5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: [warna.withValues(alpha: 0.4), warna]),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 5),
        Text('Ideal: $optMin–$optMax$satuan',
            style: const TextStyle(
                fontSize: 10, color: AppTheme.textLight)),
      ]),
    );
  }

  Widget _buildGarisWaktuKondisi() {
    final now     = DateTime.now();
    final hariIni = DateTime(now.year, now.month, now.day);
    final hs      = dataSuhu.where((d) => d.waktu.isAfter(hariIni)).toList();
    int optimal = 0, peringatan = 0, bahaya = 0;
    for (var d in hs) {
      if (d.nilai >= 18 && d.nilai <= 27)                        optimal++;
      else if ((d.nilai > 27 && d.nilai <= 35) ||
               (d.nilai < 18 && d.nilai > 10))                   peringatan++;
      else                                                        bahaya++;
    }
    final total   = optimal + peringatan + bahaya;
    final pctOpt  = total > 0 ? optimal    / total : 0.0;
    final pctWarn = total > 0 ? peringatan / total : 0.0;
    final pctDang = total > 0 ? bahaya     / total : 0.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12, offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Kondisi Suhu Hari Ini',
            style: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w700,
              color: AppTheme.textDark,
            )),
        const SizedBox(height: 4),
        Text('Berdasarkan $total pembacaan',
            style: const TextStyle(
                fontSize: 11, color: AppTheme.textLight)),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Row(children: [
            if (pctOpt  > 0)
              Expanded(flex: (pctOpt  * 100).round(),
                  child: Container(height: 14, color: AppTheme.success)),
            if (pctWarn > 0)
              Expanded(flex: (pctWarn * 100).round(),
                  child: Container(height: 14, color: AppTheme.warning)),
            if (pctDang > 0)
              Expanded(flex: (pctDang * 100).round(),
                  child: Container(height: 14, color: AppTheme.danger)),
            if (total == 0)
              Expanded(child: Container(height: 14, color: AppTheme.border)),
          ]),
        ),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _legendaKondisi('Optimal',    '${(pctOpt  * 100).round()}%',
              AppTheme.success, Icons.check_circle_outline),
          _legendaKondisi('Peringatan', '${(pctWarn * 100).round()}%',
              AppTheme.warning, Icons.warning_amber_outlined),
          _legendaKondisi('Bahaya',     '${(pctDang * 100).round()}%',
              AppTheme.danger,  Icons.dangerous_outlined),
        ]),
      ]),
    );
  }

  Widget _legendaKondisi(
      String label, String pct, Color warna, IconData ikon) {
    return Column(children: [
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.10),
          shape: BoxShape.circle,
        ),
        child: Icon(ikon, color: warna, size: 20),
      ),
      const SizedBox(height: 5),
      Text(pct,
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w800, color: warna)),
      Text(label,
          style: const TextStyle(
              fontSize: 11, color: AppTheme.textLight)),
    ]);
  }

  Widget _buildKartuKesehatanSensor() {
    final sekarang = DateTime.now();
    final diff     = _terakhirDiperbarui != null
        ? sekarang.difference(_terakhirDiperbarui!)
        : null;
    final online  = diff != null && diff.inMinutes < 2;
    final dht11Ok = suhuTerkini > 0 && humidTerkini > 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12, offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: [
        _barisKesehatan(
          Icons.developer_board_outlined, 'ESP32',
          online ? 'Terhubung' : 'Tidak Aktif',
          _terakhirDiperbarui != null
              ? 'Terakhir terlihat ${diff!.inSeconds < 60 ? '${diff.inSeconds}d' : '${diff.inMinutes}m'} lalu'
              : 'Belum ada data',
          online,
        ),
        Divider(height: 24, color: AppTheme.border),
        _barisKesehatan(
          Icons.thermostat_outlined, 'Sensor DHT11',
          dht11Ok ? 'Berfungsi' : 'Periksa Kabel',
          dht11Ok
              ? 'Membaca ${suhuTerkini.toStringAsFixed(1)}°C & ${humidTerkini.toStringAsFixed(1)}%'
              : 'Suhu atau kelembapan bernilai 0',
          dht11Ok,
        ),
        Divider(height: 24, color: AppTheme.border),
        _barisKesehatan(
          Icons.cloud_outlined, 'Firebase',
          'Terhubung',
          'Menerima data langsung dari Realtime Database',
          true,
        ),
        Divider(height: 24, color: AppTheme.border),
        _barisKesehatan(
          Icons.update_outlined, 'Terakhir Diperbarui',
          _terakhirDiperbarui != null
              ? _formatDiperbarui(_terakhirDiperbarui!)
              : 'Belum pernah',
          _terakhirDiperbarui != null
              ? 'Diperbarui pukul '
                  '${_terakhirDiperbarui!.hour.toString().padLeft(2, '0')}:'
                  '${_terakhirDiperbarui!.minute.toString().padLeft(2, '0')}'
              : 'Tarik ke bawah untuk memuat ulang',
          _terakhirDiperbarui != null,
        ),
      ]),
    );
  }

  Widget _barisKesehatan(IconData ikon, String label, String status,
      String detail, bool isOk) {
    final warna = isOk ? AppTheme.success : AppTheme.danger;
    return Row(children: [
      Container(
        width: 38, height: 38,
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(ikon, color: warna, size: 18),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              )),
          const SizedBox(height: 2),
          Text(detail,
              style: const TextStyle(
                  fontSize: 11, color: AppTheme.textLight)),
        ]),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: warna.withValues(alpha: 0.25)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            isOk ? Icons.check_circle_outline : Icons.cancel_outlined,
            size: 11, color: warna,
          ),
          const SizedBox(width: 4),
          Text(status,
              style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700,
                color: warna,
              )),
        ]),
      ),
    ]);
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// Model DataSensor
// ════════════════════════════════════════════════════════════════════════════════

class DataSensor {
  final DateTime waktu;
  final double   nilai;
  DataSensor({required this.waktu, required this.nilai});
}

// ════════════════════════════════════════════════════════════════════════════════
// GrafikGarisInteraktif
// ════════════════════════════════════════════════════════════════════════════════

class GrafikGarisInteraktif extends StatefulWidget {
  final String judul, subjudul;
  final List<DataSensor> data;
  final Color warnaGaris;
  final bool tampilkanTombolFullscreen;
  final double minNilai, maxNilai;
  final String satuan;
  final int jumlahTick;
  final double? optimalMin, optimalMax;
  final String? labelOptimal;

  const GrafikGarisInteraktif({
    Key? key,
    required this.judul, required this.subjudul,
    required this.data,  required this.warnaGaris,
    required this.minNilai, required this.maxNilai,
    required this.satuan,   required this.jumlahTick,
    this.optimalMin, this.optimalMax, this.labelOptimal,
    this.tampilkanTombolFullscreen = true,
  }) : super(key: key);

  @override
  State<GrafikGarisInteraktif> createState() =>
      _GrafikGarisInteraktifState();
}

class _GrafikGarisInteraktifState extends State<GrafikGarisInteraktif>
    with SingleTickerProviderStateMixin {

  int? _indexDipilih;
  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;
  final GlobalKey _kunciGrafik = GlobalKey();

  static const double _tinggiGrafik = 200.0;
  static const double _lebarSumbuY  = 40.0;
  static const double _radiusHit    = 26.0;

  double get _lebarCanvas {
    final box =
        _kunciGrafik.currentContext?.findRenderObject() as RenderBox?;
    return box?.size.width ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.6, end: 1.0).animate(
        CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  int? _hitTest(Offset pos) {
    final data = widget.data;
    if (data.length < 2) return null;
    final cw     = _lebarCanvas;
    if (cw == 0) return null;
    final xStep  = cw / (data.length - 1);
    final yRange = widget.maxNilai - widget.minNilai;
    final cx     = pos.dx - _lebarSumbuY;
    final cy     = pos.dy;
    int? best; double bestD = double.infinity;
    for (int i = 0; i < data.length; i++) {
      final dx = cx - i * xStep;
      final dy = cy -
          (_tinggiGrafik -
              (data[i].nilai - widget.minNilai) / yRange * _tinggiGrafik);
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < bestD) { bestD = d; best = i; }
    }
    return bestD <= _radiusHit ? best : null;
  }

  void _bukaFullScreen(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => GrafikFullScreenPage(
      judul: widget.judul,
      subjudul: widget.subjudul,
      data: widget.data,
      warnaGaris: widget.warnaGaris,
      minNilai: widget.minNilai,
      maxNilai: widget.maxNilai,
      satuan: widget.satuan,
      jumlahTick: widget.jumlahTick,
      optimalMin: widget.optimalMin,
      optimalMax: widget.optimalMax,
      labelOptimal: widget.labelOptimal,
    ),
  ));
}

  _InfoStatus _getStatus(double nilai) {
    if (widget.optimalMin == null || widget.optimalMax == null)
      return _InfoStatus('–', AppTheme.textLight);
    if (nilai < widget.optimalMin!)
      return _InfoStatus('Terlalu Rendah', AppTheme.warning);
    if (nilai > widget.optimalMax!)
      return _InfoStatus('Terlalu Tinggi', AppTheme.danger);
    return _InfoStatus('Optimal ✓', AppTheme.success);
  }

  double get _rata  => widget.data.isEmpty ? 0 : widget.data.map((e) => e.nilai).reduce((a, b) => a + b) / widget.data.length;
  double get _min   => widget.data.isEmpty ? 0 : widget.data.map((e) => e.nilai).reduce(math.min);
  double get _maks  => widget.data.isEmpty ? 0 : widget.data.map((e) => e.nilai).reduce(math.max);

  _InfoTren get _tren {
    final d = widget.data;
    if (d.length < 4) return _InfoTren(0, _ArahTren.datar);
    final tengah = d.length ~/ 2;
    double rata(List<DataSensor> s) =>
        s.map((e) => e.nilai).reduce((a, b) => a + b) / s.length;
    final awal  = rata(d.sublist(0, tengah));
    final akhir = rata(d.sublist(tengah));
    final diff  = akhir - awal;
    final pct   = awal == 0 ? 0.0 : (diff / awal * 100);
    if (pct.abs() < 0.5) return _InfoTren(0, _ArahTren.datar);
    return _InfoTren(pct, pct > 0 ? _ArahTren.naik : _ArahTren.turun);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    if (data.isEmpty || data.length < 2) return _kartuKosong();

    final indeksLabel  = <int>[];
    final langkahLabel = math.max(1, (data.length / 5).ceil());
    for (int i = 0; i < data.length; i += langkahLabel)
      indeksLabel.add(i);
    if (data.length > 1 && !indeksLabel.contains(data.length - 1))
      indeksLabel.add(data.length - 1);

    final nilaiTerkini  = data.last.nilai;
    final statusTerkini = _getStatus(nilaiTerkini);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16, offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: widget.warnaGaris.withValues(alpha: 0.04),
            blurRadius: 24, offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38, height: 38,
                decoration: BoxDecoration(
                  color: widget.warnaGaris.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  widget.satuan == '°C'
                      ? Icons.thermostat_outlined
                      : Icons.air_outlined,
                  color: widget.warnaGaris, size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.judul,
                        style: const TextStyle(
                          color: AppTheme.textDark, fontSize: 16,
                          fontWeight: FontWeight.w700,
                        )),
                    Text(widget.subjudul,
                        style: const TextStyle(
                            color: AppTheme.textLight, fontSize: 11)),
                  ],
                ),
              ),
              if (widget.tampilkanTombolFullscreen)
                const SizedBox(width: 8),
                if (widget.tampilkanTombolFullscreen)
                  GestureDetector(
                    onTap: () => _bukaFullScreen(context),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                      color: widget.warnaGaris.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(Icons.open_in_full_rounded,
                        size: 16, color: widget.warnaGaris),
                  ),
                ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(
                  '${nilaiTerkini.toStringAsFixed(1)}${widget.satuan}',
                  style: TextStyle(
                    color: widget.warnaGaris, fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _PilTren(tren: _tren, satuan: widget.satuan),
                  const SizedBox(width: 5),
                  AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (_, __) => Opacity(
                      opacity: _pulseAnim.value,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusTerkini.warna.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: statusTerkini.warna
                                  .withValues(alpha: 0.30)),
                        ),
                        child: Text(statusTerkini.label,
                            style: TextStyle(
                              color: statusTerkini.warna, fontSize: 9,
                              fontWeight: FontWeight.w700,
                            )),
                      ),
                    ),
                  ),
                ]),
              ]),
            ],
          ),
        ),

        // Statistik mini
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppTheme.inputBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(children: [
              _StatMini(label: 'RATA', nilai: '${_rata.toStringAsFixed(1)}${widget.satuan}', warna: widget.warnaGaris),
              const SizedBox(width: 8),
              _pemisahVertikal(),
              const SizedBox(width: 8),
              _StatMini(label: 'MIN',  nilai: '${_min.toStringAsFixed(1)}${widget.satuan}',  warna: AppTheme.textLight),
              const SizedBox(width: 8),
              _pemisahVertikal(),
              const SizedBox(width: 8),
              _StatMini(label: 'MAKS', nilai: '${_maks.toStringAsFixed(1)}${widget.satuan}', warna: AppTheme.danger),
              if (widget.optimalMin != null) ...[
                const SizedBox(width: 8),
                _pemisahVertikal(),
                const SizedBox(width: 8),
                _StatMini(
                  label: 'IDEAL',
                  nilai: '${widget.optimalMin!.toInt()}–${widget.optimalMax!.toInt()}${widget.satuan}',
                  warna: AppTheme.success,
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 14),

        // Area grafik
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 20),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) {
              final hit = _hitTest(d.localPosition);
              if (hit != null && hit != _indexDipilih)
                HapticFeedback.selectionClick();
              setState(() => _indexDipilih = hit);
            },
            child: SizedBox(
              height: _tinggiGrafik,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _lebarSumbuY,
                    child: CustomPaint(
                      painter: _PainterSumbuY(
                        minNilai: widget.minNilai,
                        maxNilai: widget.maxNilai,
                        jumlahTick: widget.jumlahTick,
                      ),
                    ),
                  ),
                  Expanded(
                    key: _kunciGrafik,
                    child: Stack(clipBehavior: Clip.none, children: [
                      CustomPaint(
                        painter: _PainterGrafikGaris(
                          data: data,
                          warnaGaris: widget.warnaGaris,
                          minNilai: widget.minNilai,
                          maxNilai: widget.maxNilai,
                          jumlahTick: widget.jumlahTick,
                          optimalMin: widget.optimalMin,
                          optimalMax: widget.optimalMax,
                          indexDipilih: _indexDipilih,
                        ),
                        child: Container(),
                      ),
                      if (_indexDipilih != null)
                        _buildTooltip(_indexDipilih!, data),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Sumbu X
        Padding(
          padding: EdgeInsets.only(
              left: 4 + _lebarSumbuY, right: 20),
          child: Container(height: 1, color: AppTheme.border),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: EdgeInsets.only(
              left: 4 + _lebarSumbuY, right: 20),
          child: SizedBox(
            height: 20,
            child: CustomPaint(
              painter: _PainterSumbuX(
                  data: data, indeksLabel: indeksLabel),
              child: Container(),
            ),
          ),
        ),

        // Legenda
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Row(children: [
            Container(
              width: 20, height: 3,
              decoration: BoxDecoration(
                color: widget.warnaGaris,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 5),
            const Text('Pembacaan',
                style: TextStyle(
                    color: AppTheme.textLight, fontSize: 11)),
            if (widget.labelOptimal != null) ...[
              const SizedBox(width: 14),
              Container(
                width: 16, height: 9,
                decoration: BoxDecoration(
                  color: AppTheme.chartOptimal.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(
                      color: AppTheme.chartOptimal.withValues(alpha: 0.4)),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${widget.labelOptimal} '
                '(${widget.optimalMin!.toInt()}–${widget.optimalMax!.toInt()}${widget.satuan})',
                style: const TextStyle(
                    color: AppTheme.textLight, fontSize: 11),
              ),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _pemisahVertikal() => Container(
        width: 1, height: 28,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.transparent,
              AppTheme.border,
              Colors.transparent,
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
      );

  Widget _kartuKosong() {
  final adaSatuTitik = widget.data.length == 1;
  return Container(
    height: 160,
    decoration: BoxDecoration(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppTheme.border),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 56, height: 56,
          decoration: const BoxDecoration(
            color: AppTheme.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            adaSatuTitik ? Icons.timeline_outlined : Icons.bar_chart_outlined,
            color: AppTheme.primary, size: 26,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          adaSatuTitik
              ? '${widget.data.first.nilai.toStringAsFixed(1)}${widget.satuan}'
              : 'Belum ada data',
          style: const TextStyle(
            fontSize: 14, fontWeight: FontWeight.w700,
            color: AppTheme.textDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          adaSatuTitik
              ? 'Baru 1 pembacaan \u2014 grafik butuh minimal 2 titik'
              : 'Tarik ke bawah untuk memuat ulang',
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 11, color: AppTheme.textLight),
        ),
      ],
    ),
  );
}

  Widget _buildTooltip(int index, List<DataSensor> data) {
    final cw = _lebarCanvas;
    if (cw == 0) return const SizedBox();
    final pt     = data[index];
    final t      = pt.waktu;
    final tStr   = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    final vStr   = '${pt.nilai.toStringAsFixed(1)}${widget.satuan}';
    final st     = _getStatus(pt.nilai);
    final xStep  = cw / (data.length - 1);
    final yRange = widget.maxNilai - widget.minNilai;
    final dotX   = index * xStep;
    final dotY   = _tinggiGrafik -
        ((pt.nilai - widget.minNilai) / yRange * _tinggiGrafik);
    const tw = 105.0; const th = 62.0; const ah = 6.0;
    final left  = (dotX - tw / 2).clamp(0.0, cw - tw);
    final above = dotY > th + ah + 10;
    final top   = above ? dotY - th - ah - 4 : dotY + 10 + ah;

    final bubble = Container(
      width: tw, height: th,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: widget.warnaGaris.withValues(alpha: 0.25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 14, offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(vStr,
              style: TextStyle(
                color: widget.warnaGaris, fontSize: 16,
                fontWeight: FontWeight.w800, height: 1.0,
              )),
          const SizedBox(height: 3),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.access_time_outlined,
                size: 9, color: AppTheme.textLight),
            const SizedBox(width: 3),
            Text(tStr,
                style: const TextStyle(
                    color: AppTheme.textLight, fontSize: 10)),
          ]),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: st.warna.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(st.label,
                style: TextStyle(
                  color: st.warna, fontSize: 8,
                  fontWeight: FontWeight.w700,
                )),
          ),
        ],
      ),
    );

    final anak = CustomPaint(
      size: const Size(12, ah),
      painter: _PainterPanah(
        warna: AppTheme.surface,
        warnaBorder: widget.warnaGaris.withValues(alpha: 0.25),
        menunjukBawah: above,
      ),
    );

    return Positioned(
      left: left, top: top,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: above ? [bubble, anak] : [anak, bubble],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// GrafikFullScreenPage — tampilan grafik diperbesar, scroll horizontal
// ════════════════════════════════════════════════════════════════════════════════

class GrafikFullScreenPage extends StatefulWidget {
  final String judul, subjudul;
  final List<DataSensor> data;
  final Color warnaGaris;
  final double minNilai, maxNilai;
  final String satuan;
  final int jumlahTick;
  final double? optimalMin, optimalMax;
  final String? labelOptimal;

  const GrafikFullScreenPage({
    Key? key,
    required this.judul, required this.subjudul,
    required this.data,  required this.warnaGaris,
    required this.minNilai, required this.maxNilai,
    required this.satuan,   required this.jumlahTick,
    this.optimalMin, this.optimalMax, this.labelOptimal,
  }) : super(key: key);

  @override
  State<GrafikFullScreenPage> createState() => _GrafikFullScreenPageState();
}

class _GrafikFullScreenPageState extends State<GrafikFullScreenPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const lebarPerTitik = 48.0;
    final lebarKonten = widget.data.length * lebarPerTitik;
    final lebarLayar   = MediaQuery.of(context).size.width - 32;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        title: Text(widget.judul),
        elevation: 0,
      ),
      body: SafeArea(
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: lebarKonten > lebarLayar ? lebarKonten : lebarLayar,
            child: GrafikGarisInteraktif(
              judul: widget.judul,
              subjudul: widget.subjudul,
              data: widget.data,
              warnaGaris: widget.warnaGaris,
              minNilai: widget.minNilai,
              maxNilai: widget.maxNilai,
              satuan: widget.satuan,
              jumlahTick: widget.jumlahTick,
              optimalMin: widget.optimalMin,
              optimalMax: widget.optimalMax,
              labelOptimal: widget.labelOptimal,
              tampilkanTombolFullscreen: false,
            ),
          ),
        ),
      ),
    ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════════
// Kelas pendukung
// ════════════════════════════════════════════════════════════════════════════════

enum _ArahTren { naik, turun, datar }
class _InfoTren   { final double pct; final _ArahTren arah;  const _InfoTren(this.pct, this.arah); }
class _InfoStatus { final String label; final Color warna;   const _InfoStatus(this.label, this.warna); }

class _PilTren extends StatelessWidget {
  final _InfoTren tren; final String satuan;
  const _PilTren({required this.tren, required this.satuan});

  @override
  Widget build(BuildContext context) {
    if (tren.arah == _ArahTren.datar) return const SizedBox.shrink();
    final naik  = tren.arah == _ArahTren.naik;
    final warna = naik ? AppTheme.danger : AppTheme.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: warna.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(naik ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            size: 11, color: warna),
        const SizedBox(width: 2),
        Text('${tren.pct.abs().toStringAsFixed(1)}%',
            style: TextStyle(
                fontSize: 9, fontWeight: FontWeight.w700, color: warna)),
      ]),
    );
  }
}

class _StatMini extends StatelessWidget {
  final String label, nilai; final Color warna;
  const _StatMini({required this.label, required this.nilai, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(
            color: AppTheme.textLight, fontSize: 8,
            letterSpacing: 0.8, fontWeight: FontWeight.w700,
          )),
      const SizedBox(height: 2),
      Text(nilai,
          style: TextStyle(
              color: warna, fontSize: 12, fontWeight: FontWeight.w800)),
    ]);
  }
}

class _PainterGrafikGaris extends CustomPainter {
  final List<DataSensor> data;
  final Color warnaGaris;
  final double minNilai, maxNilai;
  final int jumlahTick;
  final double? optimalMin, optimalMax;
  final int? indexDipilih;

  _PainterGrafikGaris({
    required this.data, required this.warnaGaris,
    required this.minNilai, required this.maxNilai,
    required this.jumlahTick,
    this.optimalMin, this.optimalMax, this.indexDipilih,
  });

  double _keY(double v, double h) =>
      h - ((v - minNilai) / (maxNilai - minNilai) * h);

  Offset _titikDot(int i, Size size) {
    if (data.length <= 1)
      return Offset(size.width / 2, _keY(data[i].nilai, size.height));
    return Offset(i * size.width / (data.length - 1),
        _keY(data[i].nilai, size.height));
  }

  Path _jalanHalus(Size size) {
    final path  = Path();
    if (data.isEmpty || data.length <= 1) return path;
    final xStep = size.width / (data.length - 1);
    path.moveTo(0, _keY(data[0].nilai, size.height));
    for (int i = 1; i < data.length; i++) {
      final prev = Offset(
          (i - 1) * xStep, _keY(data[i - 1].nilai, size.height));
      final curr = Offset(i * xStep, _keY(data[i].nilai, size.height));
      final cpX  = (prev.dx + curr.dx) / 2;
      path.cubicTo(cpX, prev.dy, cpX, curr.dy, curr.dx, curr.dy);
    }
    return path;
  }

  void _gambarDashedLine(Canvas c, Offset a, Offset b, Paint p) {
    const dw = 5.0, gw = 4.0;
    double x = a.dx;
    while (x < b.dx) {
      c.drawLine(Offset(x, a.dy),
          Offset((x + dw).clamp(0, b.dx), a.dy), p);
      x += dw + gw;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty || data.length < 2) return;

    // Grid lines
    for (int i = 0; i < jumlahTick; i++) {
      final y = size.height - (i / (jumlahTick - 1)) * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y),
          Paint()
            ..color = AppTheme.chartGrid
                .withValues(alpha: i == 0 ? 0.0 : 0.7)
            ..strokeWidth = 0.8);
    }

    // Zona optimal
    if (optimalMin != null && optimalMax != null) {
      final bandTop    =
          _keY(optimalMax!, size.height).clamp(0.0, size.height);
      final bandBottom =
          _keY(optimalMin!, size.height).clamp(0.0, size.height);
      canvas.drawRect(
        Rect.fromLTRB(0, bandTop, size.width, bandBottom),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, bandTop), Offset(0, bandBottom),
            [
              AppTheme.chartOptimal.withValues(alpha: 0.15),
              AppTheme.chartOptimal.withValues(alpha: 0.05),
            ],
          )
          ..style = PaintingStyle.fill,
      );
      final dp = Paint()
        ..color       = AppTheme.chartOptimal.withValues(alpha: 0.50)
        ..strokeWidth = 1.0
        ..style       = PaintingStyle.stroke;
      _gambarDashedLine(
          canvas, Offset(0, bandTop), Offset(size.width, bandTop), dp);
      _gambarDashedLine(
          canvas, Offset(0, bandBottom), Offset(size.width, bandBottom), dp);
    }

    // Area fill
    final jalanHalus = _jalanHalus(size);
    final areaPath   = Path.from(jalanHalus)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0), Offset(0, size.height),
          [
            warnaGaris.withValues(alpha: 0.20),
            warnaGaris.withValues(alpha: 0.02),
          ],
        )
        ..style = PaintingStyle.fill,
    );

    // Garis utama
    canvas.drawPath(
      jalanHalus,
      Paint()
        ..color       = warnaGaris
        ..strokeWidth = 2.5
        ..style       = PaintingStyle.stroke
        ..strokeCap   = StrokeCap.round
        ..strokeJoin  = StrokeJoin.round,
    );

    // Crosshair
    if (indexDipilih != null) {
      final sel = _titikDot(indexDipilih!, size);
      _gambarDashedLine(
        canvas,
        Offset(sel.dx, 0), Offset(sel.dx, size.height),
        Paint()
          ..color       = warnaGaris.withValues(alpha: 0.35)
          ..strokeWidth = 1.2
          ..style       = PaintingStyle.stroke,
      );
    }

    // Titik data
    final xStep =
        data.length > 1 ? size.width / (data.length - 1) : size.width;
    for (int i = 0; i < data.length; i++) {
      final v = data[i].nilai;
      final x = i * xStep;
      final y = _keY(v, size.height);
      if (x.isNaN || y.isNaN || x.isInfinite || y.isInfinite) continue;
      final pt         = Offset(x, y);
      final isOptimal  = optimalMin != null && optimalMax != null &&
          v >= optimalMin! && v <= optimalMax!;
      final isSelected = indexDipilih == i;
      final warnaDot   = isOptimal ? AppTheme.chartOptimal : warnaGaris;
      final r          = isSelected ? 7.0 : 4.0;

      if (isSelected) {
        canvas.drawCircle(
            pt, 16, Paint()..color = warnaDot.withValues(alpha: 0.06));
        canvas.drawCircle(
            pt, r + 3, Paint()..color = warnaDot.withValues(alpha: 0.18));
      }
      canvas.drawCircle(pt, r + 2.0, Paint()..color = AppTheme.surface);
      canvas.drawCircle(pt, r, Paint()..color = warnaDot);
    }
  }

  @override
  bool shouldRepaint(_PainterGrafikGaris old) =>
      old.indexDipilih != indexDipilih || old.data != data;
}

class _PainterSumbuY extends CustomPainter {
  final double minNilai, maxNilai; final int jumlahTick;
  _PainterSumbuY({required this.minNilai, required this.maxNilai,
      required this.jumlahTick});

  @override
  void paint(Canvas canvas, Size size) {
    final tp    = TextPainter(textDirection: TextDirection.ltr);
    final range = maxNilai - minNilai;
    for (int i = 0; i < jumlahTick; i++) {
      final v = minNilai + (range / (jumlahTick - 1)) * i;
      final y = size.height - (i / (jumlahTick - 1)) * size.height;
      tp.text = TextSpan(
        text: v.toInt().toString(),
        style: const TextStyle(
          fontSize: 10, color: AppTheme.textLight,
          fontWeight: FontWeight.w600,
        ),
      );
      tp.layout(maxWidth: 40);
      tp.paint(canvas, Offset(40 - tp.width - 4, y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_PainterSumbuY old) => false;
}

class _PainterSumbuX extends CustomPainter {
  final List<DataSensor> data; final List<int> indeksLabel;
  _PainterSumbuX({required this.data, required this.indeksLabel});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty || data.length < 2) return;
    final tp    = TextPainter(textDirection: TextDirection.ltr);
    final xStep = size.width / (data.length - 1);
    for (final i in indeksLabel) {
      final t     = data[i].waktu;
      final label =
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      tp.text = TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 10, color: AppTheme.textLight,
          fontWeight: FontWeight.w600,
        ),
      );
      tp.layout();
      tp.paint(canvas, Offset(i * xStep - tp.width / 2, 0));
    }
  }

  @override
  bool shouldRepaint(_PainterSumbuX old) => false;
}

class _PainterPanah extends CustomPainter {
  final Color warna, warnaBorder; final bool menunjukBawah;
  _PainterPanah({required this.warna, required this.warnaBorder,
      required this.menunjukBawah});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (menunjukBawah) {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width / 2, size.height);
    } else {
      path.moveTo(size.width / 2, 0);
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = warna);
    canvas.drawPath(path,
        Paint()
          ..color       = warnaBorder
          ..style       = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_PainterPanah old) => old.warna != warna;
}

// ════════════════════════════════════════════════════════════════════════════════
// PanelStatusSensor — Kartu gauge arc
// ════════════════════════════════════════════════════════════════════════════════

class PanelStatusSensor extends StatelessWidget {
  final double suhu, humid;
  const PanelStatusSensor({Key? key, required this.suhu, required this.humid})
      : super(key: key);

  static _KonteksSensor _konteksSuhu(double v) {
    if (v < 10)  return _KonteksSensor('Sangat Dingin', Icons.ac_unit_outlined,              const Color(0xFF3B82F6), 'Tanaman berisiko rusak akibat suhu dingin.');
    if (v < 18)  return _KonteksSensor('Sejuk',         Icons.cloud_outlined,                 const Color(0xFF60A5FA), 'Sedikit di bawah ideal. Pertumbuhan bisa melambat.');
    if (v <= 27) return _KonteksSensor('Optimal',       Icons.check_circle_outline,           AppTheme.chartTemp,     'Rentang sempurna untuk pertumbuhan sehat!');
    if (v <= 35) return _KonteksSensor('Hangat',        Icons.wb_sunny_outlined,              const Color(0xFFD97706), 'Di atas ideal. Pastikan sirkulasi udara cukup.');
    return       _KonteksSensor('Terlalu Panas',        Icons.local_fire_department_outlined, AppTheme.danger,         'Sangat panas! Aktifkan pendingin segera!');
  }

  static _KonteksSensor _konteksHumid(double v) {
    if (v < 20)  return _KonteksSensor('Sangat Kering', Icons.water_drop_outlined,   const Color(0xFFEA580C),  'Kritis! Tanaman akan layu!');
    if (v < 40)  return _KonteksSensor('Kering',        Icons.opacity_outlined,      const Color(0xFFD97706),  'Di bawah ideal. Pertimbangkan penyiraman.');
    if (v <= 70) return _KonteksSensor('Optimal',       Icons.check_circle_outline,  AppTheme.chartHumid,      'Kelembapan ideal untuk tanaman!');
    if (v <= 80) return _KonteksSensor('Lembap',        Icons.waves_outlined,        const Color(0xFF0284C7),  'Sedikit tinggi. Tingkatkan ventilasi.');
    return       _KonteksSensor('Sangat Lembap',        Icons.water_outlined,        const Color(0xFF7C3AED),  'Risiko busuk akar dan jamur.');
  }

  @override
  Widget build(BuildContext context) {
    final ks       = _konteksSuhu(suhu);
    final kh       = _konteksHumid(humid);
    final pctSuhu  = ((suhu  - 0)  / 50).clamp(0.0, 1.0);
    final pctHumid = ((humid - 20) / 70).clamp(0.0, 1.0);
    final keduaOpt = ks.status == 'Optimal' && kh.status == 'Optimal';

    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _KartuGauge(
          label: 'Suhu', nilai: suhu, satuan: '°C',
          pct: pctSuhu, ctx: ks, ikon: Icons.thermostat_outlined,
          scaleMin: 0, scaleMax: 50, optMin: 18, optMax: 27,
        )),
        const SizedBox(width: 12),
        Expanded(child: _KartuGauge(
          label: 'Kelembapan', nilai: humid, satuan: '%',
          pct: pctHumid, ctx: kh, ikon: Icons.air_outlined,
          scaleMin: 20, scaleMax: 90, optMin: 40, optMax: 70,
        )),
      ]),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: keduaOpt
              ? AppTheme.primarySoft
              : AppTheme.warning.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: keduaOpt
                ? AppTheme.border
                : AppTheme.warning.withValues(alpha: 0.30),
          ),
        ),
        child: Row(children: [
          Icon(
            keduaOpt
                ? Icons.check_circle_outline
                : Icons.info_outline,
            color: keduaOpt ? AppTheme.primary : AppTheme.warning,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              keduaOpt
                  ? 'Kondisi sangat baik — tanaman Anda tumbuh optimal!'
                  : '${ks.status != 'Optimal' ? ks.saran : kh.saran}',
              style: TextStyle(
                color: keduaOpt ? AppTheme.primary : AppTheme.warning,
                fontSize: 12, fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _KartuGauge extends StatelessWidget {
  final String label, satuan;
  final double nilai, pct, scaleMin, scaleMax, optMin, optMax;
  final _KonteksSensor ctx;
  final IconData ikon;

  const _KartuGauge({
    required this.label, required this.nilai, required this.satuan,
    required this.pct, required this.ctx, required this.ikon,
    required this.scaleMin, required this.scaleMax,
    required this.optMin,   required this.optMax,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ctx.warna.withValues(alpha: 0.20)),
        boxShadow: [
          BoxShadow(
            color: ctx.warna.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Icon(ikon, color: ctx.warna, size: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: ctx.warna.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ctx.warna.withValues(alpha: 0.25)),
            ),
            child: Text(
              ctx.status,
              style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700,
                color: ctx.warna,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Text('${nilai.toStringAsFixed(1)}$satuan',
            style: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w800,
              color: ctx.warna, letterSpacing: -0.5,
            )),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: AppTheme.textLight)),
        const SizedBox(height: 10),
        Text('Ideal ${optMin.toInt()}–${optMax.toInt()}$satuan',
            style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600,
              color: ctx.warna.withValues(alpha: 0.70),
            )),
      ]),
    );
  }
}


class _KonteksSensor {
  final String status, saran;
  final IconData ikon;
  final Color warna;
  const _KonteksSensor(this.status, this.ikon, this.warna, this.saran);
}

class PainterArcGauge extends CustomPainter {
  final double persentase, optMin, optMax;
  final Color  warna;
  const PainterArcGauge({
    required this.persentase, required this.warna,
    required this.optMin,     required this.optMax,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx     = size.width / 2;
    final cy     = size.height - 4;
    final radius = size.width / 2 - 8;
    const strokeW = 9.0;
    const mulai   = math.pi;
    const penuh   = math.pi;

    // Track
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      mulai, penuh, false,
      Paint()
        ..color       = AppTheme.border
        ..strokeWidth = strokeW
        ..style       = PaintingStyle.stroke
        ..strokeCap   = StrokeCap.round,
    );

    // Zona optimal
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      mulai + optMin * penuh, (optMax - optMin) * penuh, false,
      Paint()
        ..color       = AppTheme.success.withValues(alpha: 0.20)
        ..strokeWidth = strokeW + 3
        ..style       = PaintingStyle.stroke
        ..strokeCap   = StrokeCap.butt,
    );

    // Nilai terkini
    if (persentase > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: radius),
        mulai, persentase * penuh, false,
        Paint()
          ..shader = ui.Gradient.sweep(
            Offset(cx, cy),
            [warna.withValues(alpha: 0.4), warna],
            [0.0, 1.0], TileMode.clamp,
            mulai, mulai + persentase * penuh,
          )
          ..strokeWidth = strokeW
          ..style       = PaintingStyle.stroke
          ..strokeCap   = StrokeCap.round,
      );
    }

    // Jarum penunjuk
    final sudut = mulai + persentase * penuh;
    final tipX  = cx + radius * math.cos(sudut);
    final tipY  = cy + radius * math.sin(sudut);
    canvas.drawCircle(Offset(tipX, tipY), 5, Paint()..color = warna);
    canvas.drawCircle(
      Offset(tipX, tipY), 5,
      Paint()
        ..color       = Colors.white.withValues(alpha: 0.5)
        ..style       = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(PainterArcGauge old) =>
      old.persentase != persentase || old.warna != warna;
}