import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/captcha_box.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  final void Function(AppUser user) onAuthenticated;
  const LoginScreen({super.key, required this.onAuthenticated});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _captchaKey = GlobalKey<CaptchaBoxState>();

  String _captchaToken = '';
  String _captchaAnswer = '';
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ApiService.login(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        captchaToken: _captchaToken,
        captchaAnswer: _captchaAnswer,
      );
      if (!mounted) return;
      widget.onAuthenticated(user);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
      _captchaKey.currentState?.refresh();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.precision_manufacturing_outlined,
                      size: 52, color: AppTheme.navy),
                  const SizedBox(height: 10),
                  const Text(
                    'BenchPass',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Campus Lab Equipment & Maker-Space Loan System',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Sign In (24-Hour Session)',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              ActionChip(
                                avatar: const Icon(Icons.school_outlined, size: 15),
                                label: const Text('Student', style: TextStyle(fontSize: 12)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  _emailCtrl.text = 'student1@campus.edu';
                                  _passCtrl.text = 'password';
                                }),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.engineering_outlined, size: 15),
                                label: const Text('Attendant', style: TextStyle(fontSize: 12)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  _emailCtrl.text = 'attendant1@campus.edu';
                                  _passCtrl.text = 'password';
                                }),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.admin_panel_settings_outlined, size: 15),
                                label: const Text('Admin', style: TextStyle(fontSize: 12)),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() {
                                  _emailCtrl.text = 'admin@campus.edu';
                                  _passCtrl.text = 'password';
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Campus Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Password',
                              prefixIcon: Icon(Icons.lock_outline),
                            ),
                          ),
                          const SizedBox(height: 12),
                          CaptchaBox(
                            key: _captchaKey,
                            onChanged: (token, ans) {
                              _captchaToken = token;
                              _captchaAnswer = ans;
                            },
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Text(_error!,
                                style: const TextStyle(
                                    color: AppTheme.crimson, fontSize: 13)),
                          ],
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text('Sign In'),
                          ),
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => RegisterScreen(
                                    onAuthenticated: (u) {
                                      Navigator.pop(context);
                                      widget.onAuthenticated(u);
                                    },
                                  ),
                                ),
                              );
                            },
                            child: const Text('New user? Verify email & create account'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
