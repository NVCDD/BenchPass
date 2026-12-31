import 'package:flutter/material.dart';
import '../../models/models.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/captcha_box.dart';

/// Registration with mandatory Email Existence Verification (6-digit OTP) + CAPTCHA.
class RegisterScreen extends StatefulWidget {
  final void Function(AppUser user) onAuthenticated;
  const RegisterScreen({super.key, required this.onAuthenticated});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _deptCtrl = TextEditingController();
  final _captchaKey = GlobalKey<CaptchaBoxState>();

  String _role = 'borrower';
  String _captchaToken = '';
  String _captchaAnswer = '';
  bool _otpSent = false;
  bool _emailVerified = false;
  bool _loading = false;
  String? _statusMsg;
  String? _error;

  Future<void> _sendOtp() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusMsg = null;
    });
    try {
      final res = await ApiService.sendOtp(_emailCtrl.text.trim());
      if (!mounted) return;
      final debugOtp = res['debug_otp']?.toString();
      setState(() {
        _otpSent = true;
        _statusMsg = debugOtp != null
            ? '${res['message']} (Dev OTP: $debugOtp)'
            : res['message'].toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusMsg = null;
    });
    try {
      final res = await ApiService.verifyOtp(_emailCtrl.text.trim(), _otpCtrl.text.trim());
      if (!mounted) return;
      setState(() {
        _emailVerified = true;
        _statusMsg = res['message'].toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ApiService.register(
        fullName: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        role: _role,
        idNumber: _idCtrl.text.trim(),
        department: _deptCtrl.text.trim(),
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
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _passCtrl.dispose();
    _idCtrl.dispose();
    _deptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create BenchPass Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Step 1: Verify Your Email Exists',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _emailCtrl,
                        enabled: !_emailVerified,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email Address'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: (_loading || _emailVerified) ? null : _sendOtp,
                      child: Text(_otpSent ? 'Resend' : 'Send Code'),
                    ),
                  ],
                ),
                if (_otpSent && !_emailVerified) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _otpCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '6-Digit Verification Code',
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: _loading ? null : _verifyOtp,
                        child: const Text('Verify'),
                      ),
                    ],
                  ),
                ],
                if (_statusMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(_statusMsg!,
                      style: const TextStyle(color: AppTheme.teal, fontSize: 13, fontWeight: FontWeight.w600)),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),
                const Text('Step 2: Account Details & CAPTCHA',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Account Role'),
                  items: const [
                    DropdownMenuItem(value: 'borrower', child: Text('Borrower (Student)')),
                    DropdownMenuItem(value: 'attendant', child: Text('Lab Attendant (Custodian)')),
                  ],
                  onChanged: (v) => setState(() => _role = v ?? 'borrower'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _idCtrl,
                  decoration: const InputDecoration(labelText: 'Student / Staff ID'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _deptCtrl,
                  decoration: const InputDecoration(labelText: 'Department (e.g. Computer Science)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password (min 6 chars)'),
                ),
                const SizedBox(height: 12),
                CaptchaBox(
                  key: _captchaKey,
                  onChanged: (t, a) {
                    _captchaToken = t;
                    _captchaAnswer = a;
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: AppTheme.crimson, fontSize: 13)),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: (_loading || !_emailVerified) ? null : _register,
                  child: Text(_emailVerified ? 'Complete Registration' : 'Verify Email First'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
