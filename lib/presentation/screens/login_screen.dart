import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/models/user_model.dart';
import '../../services/api_service.dart';
import '../widgets/animated_background.dart';
import 'main_shell.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _isRegister = false;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    try {
      final result = _isRegister
          ? await ApiService.register(
              username: username,
              name: username,
              password: password,
            )
          : await ApiService.login(
              username: username,
              password: password,
            );

      if (!mounted) return;
      if (result['success'] == true) {
        final user = result['user'] as UserModel;
        await ApiService.setCurrentUser(user);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainShell()),
        );
      } else {
        _showError(result['error'] ?? 'عملیات انجام نشد');
      }
    } catch (e) {
      if (mounted) _showError('خطا: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: GoogleFonts.vazirmatn())),
    );
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: AnimatedBackground(
        blobCount: 5,
        intensity: 0.7,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                theme.colorScheme.primary.withOpacity(.85),
                theme.colorScheme.primary.withOpacity(.5),
                theme.colorScheme.background,
              ],
              stops: const [0, .35, .75],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      Container(
                        width: 116,
                        height: 116,
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.local_library_rounded,
                              size: 64,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ).animate().fadeIn().scale(),
                      const SizedBox(height: 22),
                      Text(
                        'کتابخانه شهید بهشتی',
                        style: GoogleFonts.vazirmatn(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'مدرسه استعدادهای درخشان شهید بهشتی',
                        style: GoogleFonts.vazirmatn(color: Colors.white70),
                      ),
                      const SizedBox(height: 28),
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            children: [
                              Icon(
                                _isRegister
                                    ? Icons.person_add_alt_1_rounded
                                    : Icons.lock_outline_rounded,
                                size: 34,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _isRegister
                                    ? 'ساخت حساب کاربری'
                                    : 'ورود به حساب کاربری',
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _usernameController,
                                textInputAction: TextInputAction.next,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                  labelText: 'نام خودتان یا نام کاربری',
                                  prefixIcon:
                                      Icon(Icons.person_outline_rounded),
                                  helperText:
                                      'نام نمایشی می‌تواند فارسی و دارای فاصله باشد',
                                ),
                                validator: (value) {
                                  final v = (value ?? '').trim();
                                  if (v.length < 3 || v.length > 40) {
                                    return 'نام کاربری باید بین ۳ تا ۴۰ نویسه باشد';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                maxLength: 6,
                                keyboardType: TextInputType.visiblePassword,
                                decoration: InputDecoration(
                                  labelText: 'رمز عبور ۶ نویسه‌ای',
                                  counterText: '',
                                  prefixIcon:
                                      const Icon(Icons.password_rounded),
                                  suffixIcon: IconButton(
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                    icon: Icon(_obscurePassword
                                        ? Icons.visibility_rounded
                                        : Icons.visibility_off_rounded),
                                  ),
                                ),
                                validator: (value) {
                                  if ((value ?? '').length != 6) {
                                    return 'رمز عبور باید دقیقاً ۶ نویسه باشد';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 22),
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _isLoading ? null : _submit,
                                  child: _isLoading
                                      ? const CircularProgressIndicator()
                                      : Text(
                                          _isRegister ? 'ثبت‌نام' : 'ورود',
                                          style: GoogleFonts.vazirmatn(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: _isLoading
                                    ? null
                                    : () => setState(
                                        () => _isRegister = !_isRegister),
                                child: Text(
                                  _isRegister
                                      ? 'حساب دارم؛ ورود'
                                      : 'حساب ندارم؛ ثبت‌نام',
                                  style: GoogleFonts.vazirmatn(),
                                ),
                              ),
                              Text(
                                'برای ورود و ثبت‌نام، اتصال اینترنت لازم است.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.vazirmatn(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurface
                                      .withOpacity(.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ).animate().fadeIn(delay: 200.ms).slideY(begin: .12),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
