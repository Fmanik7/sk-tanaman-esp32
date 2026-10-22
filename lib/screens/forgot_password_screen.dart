// ===== lib/screens/forgot_password_screen.dart =====
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({Key? key}) : super(key: key);

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with SingleTickerProviderStateMixin {

  final _emailController = TextEditingController();
  final _formKey         = GlobalKey<FormState>();
  bool _isLoading        = false;
  bool _emailTerkirim    = false;

  late AnimationController _animCtrl;
  late Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _kirimReset() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: _emailController.text.trim(),
      );
      if (mounted) setState(() { _emailTerkirim = true; _isLoading = false; });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _isLoading = false);
      String pesan = 'Terjadi kesalahan. Silakan coba lagi.';
      if (e.code == 'user-not-found')     pesan = 'Tidak ada akun dengan email ini.';
      else if (e.code == 'invalid-email') pesan = 'Format alamat email tidak valid.';
      else if (e.code == 'too-many-requests') pesan = 'Terlalu banyak percobaan. Coba lagi nanti.';
      else pesan = e.message ?? 'Gagal mengirim email reset.';
      if (mounted) AppUtils.tampilkanSnackbar(context, pesan, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [const TombolKembali()]),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.06),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: _emailTerkirim
                        ? _buildSuksesView()
                        : _buildFormView(),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildFormView() {
    return Column(key: const ValueKey('form'), children: [
      Container(
        width: 80, height: 80,
        decoration: BoxDecoration(
          color: AppTheme.primary,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(Icons.lock_reset_outlined,
            color: Colors.white, size: 40),
      ),
      const SizedBox(height: 24),
      const Text('Lupa Kata Sandi?',
          style: TextStyle(
            fontSize: 26, fontWeight: FontWeight.w800,
            color: AppTheme.textDark, letterSpacing: -0.5,
          )),
      const SizedBox(height: 8),
      const Text(
        'Masukkan email Anda dan kami akan\nmengirimkan tautan untuk reset kata sandi.',
        style: TextStyle(
            fontSize: 14, color: AppTheme.textMid, height: 1.5),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 32),
      KartuFormAuth(
        child: Form(
          key: _formKey,
          child: Column(children: [
            FieldFormAuth(
              controller:   _emailController,
              label:        'Alamat Email',
              hint:         'contoh@email.com',
              icon:         Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              validator: (v) {
                if (v == null || v.isEmpty) return 'Masukkan alamat email Anda';
                if (!v.contains('@'))       return 'Masukkan email yang valid';
                return null;
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity, height: 52,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _kirimReset,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      AppTheme.primary.withValues(alpha: 0.4),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2.5))
                    : const Text('Kirim Tautan Reset',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700,
                            letterSpacing: 0.3)),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Text('Ingat kata sandi Anda? ',
            style: TextStyle(color: AppTheme.textMid, fontSize: 14)),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Text('Masuk',
              style: TextStyle(
                color: AppTheme.primary,
                fontSize: 14, fontWeight: FontWeight.w700,
              )),
        ),
      ]),
    ]);
  }

  Widget _buildSuksesView() {
    return Column(key: const ValueKey('sukses'), children: [
      Container(
        width: 80, height: 80,
        decoration: BoxDecoration(
          color: AppTheme.success,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppTheme.success.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(Icons.mark_email_read_outlined,
            color: Colors.white, size: 40),
      ),
      const SizedBox(height: 24),
      const Text('Email Terkirim!',
          style: TextStyle(
            fontSize: 26, fontWeight: FontWeight.w800,
            color: AppTheme.textDark, letterSpacing: -0.5,
          )),
      const SizedBox(height: 8),
      const Text('Tautan reset telah dikirim ke:',
          style: TextStyle(fontSize: 14, color: AppTheme.textMid)),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.primarySoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.email_outlined, size: 16, color: AppTheme.primary),
          const SizedBox(width: 8),
          Text(_emailController.text.trim(),
              style: const TextStyle(
                color: AppTheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              )),
        ]),
      ),
      const SizedBox(height: 24),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Langkah selanjutnya:',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textDark)),
          const SizedBox(height: 14),
          LangkahVerifikasi(nomor: '1', ikon: Icons.inbox_outlined,  teks: 'Buka kotak masuk email Anda'),
          LangkahVerifikasi(nomor: '2', ikon: Icons.folder_outlined, teks: 'Cek juga folder Spam'),
          LangkahVerifikasi(nomor: '3', ikon: Icons.link_outlined,   teks: 'Klik tautan reset kata sandi'),
          LangkahVerifikasi(nomor: '4', ikon: Icons.lock_outline,    teks: 'Buat kata sandi baru'),
          LangkahVerifikasi(nomor: '5', ikon: Icons.login_outlined,  teks: 'Masuk dengan kata sandi baru', isLast: true),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.warning.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.warning.withValues(alpha: 0.30)),
        ),
        child: const Row(children: [
          Icon(Icons.access_time_outlined, color: AppTheme.warning, size: 16),
          SizedBox(width: 8),
          Text('Tautan akan kedaluwarsa dalam 1 jam.',
              style: TextStyle(
                color: AppTheme.warning,
                fontSize: 12, fontWeight: FontWeight.w600,
              )),
        ]),
      ),
      const SizedBox(height: 24),
      SizedBox(
        width: double.infinity, height: 52,
        child: ElevatedButton.icon(
          onPressed: () => Navigator.pop(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Kembali ke Halaman Masuk',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => setState(() => _emailTerkirim = false),
        child: const Text('Kirim ulang email',
            style: TextStyle(
                color: AppTheme.textLight,
                fontSize: 13, fontWeight: FontWeight.w500)),
      ),
    ]);
  }
}