// ===== lib/screens/register_screen.dart =====
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({Key? key}) : super(key: key);

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {

  final _emailController           = TextEditingController();
  final _passwordController        = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKey                   = GlobalKey<FormState>();

  bool _isLoading              = false;
  bool _obscurePassword        = true;
  bool _obscureConfirmPassword = true;

  late AnimationController _animCtrl;
  late Animation<double>   _fadeAnim;
  late Animation<Offset>   _slideAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _fadeAnim  = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.06), end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email:    _emailController.text.trim(),
        password: _passwordController.text,
      );
      try {
        await AppDatabase.ref
            .child('users/${cred.user!.uid}')
            .set({
          'email':         _emailController.text.trim(),
          'createdAt':     ServerValue.timestamp,
          'emailVerified': false,
        });
      } catch (e) {
        debugPrint('Gagal menyimpan data pengguna ke Realtime Database: $e');
      }

      await Future.delayed(const Duration(milliseconds: 500));

      bool emailTerkirim = false;
      try {
        await cred.user!.sendEmailVerification();
        emailTerkirim = true;
      } catch (_) {}

      await FirebaseAuth.instance.signOut();
      if (mounted) setState(() => _isLoading = false);
      await Future.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
      await _showSuccessDialog(emailTerkirim);
      if (mounted) Navigator.of(context).pop();

    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _isLoading = false);
      String pesan = 'Terjadi kesalahan. Silakan coba lagi.';
      if (e.code == 'weak-password')         pesan = 'Kata sandi terlalu lemah (minimal 6 karakter).';
      else if (e.code == 'email-already-in-use') pesan = 'Akun dengan email ini sudah terdaftar.';
      else if (e.code == 'invalid-email')    pesan = 'Format alamat email tidak valid.';
      else                                   pesan = 'Kesalahan: ${e.message}';
      if (mounted) AppUtils.tampilkanSnackbar(context, pesan, isError: true);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppUtils.tampilkanSnackbar(
            context, 'Kesalahan tidak terduga: $e', isError: true);
      }
    }
  }

  Future<void> _showSuccessDialog(bool emailTerkirim) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppTheme.surface,
        contentPadding: const EdgeInsets.all(24),
        title: Column(children: [
          Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withValues(alpha: 0.25),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(Icons.check_circle_outline,
                color: Colors.white, size: 34),
          ),
          const SizedBox(height: 16),
          Text(
            emailTerkirim ? 'Akun Berhasil Dibuat!' : 'Pendaftaran Selesai',
            style: const TextStyle(
              fontSize: 20, fontWeight: FontWeight.w800,
              color: AppTheme.textDark,
            ),
            textAlign: TextAlign.center,
          ),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (emailTerkirim) ...[
            const Text('Email verifikasi telah dikirim ke:',
                style: TextStyle(color: AppTheme.textMid, fontSize: 13),
                textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(children: [
                const Icon(Icons.email_outlined,
                    size: 16, color: AppTheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _emailController.text.trim(),
                    style: const TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LangkahVerifikasi(nomor: '1', ikon: Icons.inbox_outlined,  teks: 'Buka kotak masuk email Anda'),
                  LangkahVerifikasi(nomor: '2', ikon: Icons.folder_outlined, teks: 'Cek juga folder Spam'),
                  LangkahVerifikasi(nomor: '3', ikon: Icons.link_outlined,   teks: 'Klik tautan verifikasi'),
                  LangkahVerifikasi(nomor: '4', ikon: Icons.login_outlined,  teks: 'Kembali dan masuk ke aplikasi', isLast: true),
                ],
              ),
            ),
          ] else ...[
            const Text(
              'Akun berhasil dibuat, namun email verifikasi gagal terkirim. '
              'Anda dapat meminta pengiriman ulang saat masuk.',
              style: TextStyle(
                  color: AppTheme.textMid, fontSize: 13, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ]),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: const Text('Mengerti, Masuk Sekarang',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: 16, vertical: 10),
            child: Row(children: [const TombolKembali()]),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: Column(children: [
                    const SizedBox(height: 16),
                    _buildHeader(),
                    const SizedBox(height: 32),
                    _buildForm(),
                    const SizedBox(height: 20),
                    _buildFooter(),
                    const SizedBox(height: 40),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(children: [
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
        child: const Icon(Icons.person_add_outlined,
            color: Colors.white, size: 40),
      ),
      const SizedBox(height: 20),
      const Text('Buat Akun Baru',
          style: TextStyle(
            fontSize: 26, fontWeight: FontWeight.w800,
            color: AppTheme.textDark, letterSpacing: -0.5,
          )),
      const SizedBox(height: 6),
      const Text('Daftar untuk mulai memantau taman Anda',
          style: TextStyle(fontSize: 14, color: AppTheme.textMid),
          textAlign: TextAlign.center),
    ]);
  }

  Widget _buildForm() {
    return KartuFormAuth(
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
          const SizedBox(height: 18),
          FieldFormAuth(
            controller:  _passwordController,
            label:       'Kata Sandi',
            hint:        'Minimal 6 karakter',
            icon:        Icons.lock_outline,
            obscureText: _obscurePassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppTheme.textLight, size: 20,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Masukkan kata sandi Anda';
              if (v.length < 6)           return 'Kata sandi minimal 6 karakter';
              return null;
            },
          ),
          const SizedBox(height: 18),
          FieldFormAuth(
            controller:  _confirmPasswordController,
            label:       'Konfirmasi Kata Sandi',
            hint:        'Ulangi kata sandi Anda',
            icon:        Icons.lock_outline,
            obscureText: _obscureConfirmPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: AppTheme.textLight, size: 20,
              ),
              onPressed: () => setState(
                  () => _obscureConfirmPassword = !_obscureConfirmPassword),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Konfirmasi kata sandi Anda';
              if (v != _passwordController.text)
                return 'Kata sandi tidak cocok';
              return null;
            },
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity, height: 52,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _register,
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
                  : const Text('Daftar Sekarang',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700,
                          letterSpacing: 0.3)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildFooter() {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Text('Sudah punya akun? ',
          style: TextStyle(color: AppTheme.textMid, fontSize: 14)),
      GestureDetector(
        onTap: () => Navigator.pop(context),
        child: const Text('Masuk',
            style: TextStyle(
              color: AppTheme.primary,
              fontSize: 14, fontWeight: FontWeight.w700,
            )),
      ),
    ]);
  }
}