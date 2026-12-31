import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class CaptchaBox extends StatefulWidget {
  final void Function(String token, String answer) onChanged;
  const CaptchaBox({super.key, required this.onChanged});

  @override
  State<CaptchaBox> createState() => CaptchaBoxState();
}

class CaptchaBoxState extends State<CaptchaBox> {
  String _token = '';
  String _challenge = 'Loading CAPTCHA...';
  bool _loading = true;
  final TextEditingController _answerCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _answerCtrl.clear();
    });
    try {
      final res = await ApiService.fetchCaptcha();
      if (!mounted) return;
      setState(() {
        _token = res['captcha_token'].toString();
        _challenge = res['challenge'].toString();
        _loading = false;
      });
      widget.onChanged(_token, '');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _challenge = 'Tap refresh to retry';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _answerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, size: 18, color: AppTheme.navy),
              const SizedBox(width: 6),
              const Text(
                'CAPTCHA Security Check',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const Spacer(),
              IconButton(
                onPressed: _loading ? null : refresh,
                icon: const Icon(Icons.refresh, size: 18),
                tooltip: 'New CAPTCHA',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _loading ? '...' : _challenge,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _answerCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    hintText: 'Enter answer',
                    isDense: true,
                  ),
                  onChanged: (v) => widget.onChanged(_token, v.trim()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
