// ===== lib/screens/login_screen.dart =====
import 'package:my_iot_app/screens/forgot_password_screen.dart';
import 'package:my_iot_app/screens/register_screen.dart';
import 'package:my_iot_app/theme/app_theme.dart';
import 'package:my_iot_app/utils/app_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {

  final _emailController    = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey            = GlobalKey<FormState>();
  bool _isLoading           = false;
  bool _obscurePassword     = true;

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
      begin: const Offset(0, 0.06),
      end:   Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ── Login Logic ───────────────────────────────────────────────────────────────

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email:    _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!cred.user!.emailVerified) {
        await FirebaseAuth.instance.signOut();
        if (mounted) {
          setState(() => _isLoading = false);
          await _showVerificationDialog();
        }
        return;
      }
    } on FirebaseAuthException catch (e) {
      String pesan = 'Terjadi kesalahan. Silakan coba lagi.';
      if (e.code == 'user-not-found')       pesan = 'Akun dengan email ini tidak ditemukan.';
      else if (e.code == 'wrong-password')  pesan = 'Kata sandi salah. Silakan coba lagi.';
      else if (e.code == 'invalid-credential') pesan = 'Email atau kata sandi tidak valid.';
      else if (e.code == 'too-many-requests')  pesan = 'Terlalu banyak percobaan. Coba lagi nanti.';
      if (mounted) AppUtils.tampilkanSnackbar(context, pesan, isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showVerificationDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: AppTheme.surface,
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.mark_email_unread_outlined,
                color: AppTheme.warning, size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Verifikasi Email',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          ),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          const Text(
            'Silakan verifikasi alamat email Anda sebelum masuk.',
            style: TextStyle(
                color: AppTheme.textMid, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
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
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ]),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup',
                style: TextStyle(color: AppTheme.textLight)),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              try {
                final tmp = await FirebaseAuth.instance
                    .signInWithEmailAndPassword(
                  email:    _emailController.text.trim(),
                  password: _passwordController.text,
                );
                await tmp.user!.sendEmailVerification();
                await FirebaseAuth.instance.signOut();
                if (mounted) {
                  Navigator.pop(ctx);
                  AppUtils.tampilkanSnackbar(
                    context, 'Email verifikasi telah dikirim!',
                    isError: false,
                  );
                }
              } catch (_) {}
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.send_outlined, size: 16),
            label: const Text('Kirim Ulang'),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: Column(children: [
                  const SizedBox(height: 48),
                  _buildHeader(),
                  const SizedBox(height: 40),
                  _buildForm(),
                  const SizedBox(height: 20),
                  _buildFooter(),
                  const SizedBox(height: 48),
                ]),
              ),
            ),
          ),
        ),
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
        child: const Icon(Icons.energy_savings_leaf_outlined,
            color: Colors.white, size: 40),
      ),
      const SizedBox(height: 24),
      const Text('Rumah Flora',
          style: TextStyle(
            fontSize: 26, fontWeight: FontWeight.w800,
            color: AppTheme.textDark, letterSpacing: -0.5,
          )),
      const SizedBox(height: 6),
      const Text('Masuk ke akun Anda',
          style: TextStyle(
              fontSize: 15, color: AppTheme.textMid,
              fontWeight: FontWeight.w400)),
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
            hint:        'Masukkan kata sandi Anda',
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
              return null;
            },
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(
                      builder: (_) => const ForgotPasswordScreen())),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.primary,
                padding: const EdgeInsets.symmetric(
                    horizontal: 4, vertical: 4),
              ),
              child: const Text('Lupa Kata Sandi?',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity, height: 52,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _login,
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
                  : const Text('Masuk',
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
      const Text('Belum punya akun? ',
          style: TextStyle(color: AppTheme.textMid, fontSize: 14)),
      GestureDetector(
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const RegisterScreen())),
        child: const Text('Daftar Sekarang',
            style: TextStyle(
              color: AppTheme.primary,
              fontSize: 14, fontWeight: FontWeight.w700,
            )),
      ),
    ]);
  }
}