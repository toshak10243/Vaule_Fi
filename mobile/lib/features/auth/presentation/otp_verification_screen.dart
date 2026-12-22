import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 6-digit email OTP verification screen with resend countdown.
/// Never logs or persists plaintext OTP codes.
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.email,
    required this.onVerify,
    this.onResend,
    this.initialCooldownSeconds = 60,
  });

  final String email;
  final Future<void> Function(String code) onVerify;
  final Future<void> Function()? onResend;
  final int initialCooldownSeconds;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  Timer? _timer;
  late int _remaining;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _remaining = widget.initialCooldownSeconds;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_remaining <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _remaining--;
        if (_remaining <= 0) t.cancel();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    try {
      await widget.onVerify(_codeCtrl.text.trim());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resend() async {
    if (_remaining > 0 || widget.onResend == null) return;
    await widget.onResend!();
    if (mounted) {
      setState(() => _remaining = widget.initialCooldownSeconds);
      _startTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Verify Email')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Enter the 6-digit code sent to',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.email,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _codeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: '6-digit verification code',
                        border: OutlineInputBorder(),
                        counterText: '',
                      ),
                      validator: (v) {
                        final code = v?.trim() ?? '';
                        if (code.length != 6) {
                          return 'Enter the 6-digit code';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      child: Text(_submitting ? 'Verifying...' : 'Verify Code'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _remaining > 0 ? null : _resend,
                      child: Text(
                        _remaining > 0
                            ? 'Resend code in ${_remaining}s'
                            : 'Resend code',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
