import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ikuku/shared/offline/network_errors.dart';
import 'package:ikuku/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key});

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _phoneController = TextEditingController();
  final _answerController = TextEditingController();
  final _passwordController = TextEditingController();

  String? _question;
  String _phone = '';
  bool _askingAnswer = false;
  bool _busy = false;

  // Messages shown directly under each field.
  String? _phoneError;
  String? _answerError;
  String? _passwordError;

  @override
  void dispose() {
    _phoneController.dispose();
    _answerController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String hint, {String? error}) => InputDecoration(
    hintText: hint,
    errorText: error,
    errorMaxLines: 2,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: CustomColors.primary, width: 1.5),
    ),
  );

  void _clearErrors() {
    _phoneError = null;
    _answerError = null;
    _passwordError = null;
  }

  Future<void> _submit() async {
    final client = Supabase.instance.client;
    setState(_clearErrors);

    // Validate before calling the server.
    if (!_askingAnswer) {
      if (_phoneController.text.trim().isEmpty) {
        setState(() => _phoneError = 'phone_required'.tr());
        return;
      }
    } else {
      final answer = _answerController.text.trim();
      final password = _passwordController.text;
      String? answerError;
      String? passwordError;
      if (answer.isEmpty) answerError = 'answer_required'.tr();
      if (password.length < 6) passwordError = 'password_min_length'.tr();
      if (answerError != null || passwordError != null) {
        setState(() {
          _answerError = answerError;
          _passwordError = passwordError;
        });
        return;
      }
    }

    setState(() => _busy = true);
    try {
      if (!_askingAnswer) {
        final phone = _phoneController.text.trim();
        final q = await client.rpc(
          'get_recovery_question',
          params: {'p_phone': phone},
        );
        if (!mounted) return;
        if (q is! String || q.isEmpty) {
          setState(() => _phoneError = 'user_not_found'.tr());
          return;
        }
        setState(() {
          _question = q;
          _phone = phone;
          _askingAnswer = true;
        });
      } else {
        final ok = await client.rpc(
          'reset_password_with_answer',
          params: {
            'p_phone': _phone,
            'p_answer': _answerController.text.trim(),
            'p_new_password': _passwordController.text,
          },
        );
        if (!mounted) return;
        if (ok == true) {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.of(context).pop();
          messenger.showSnackBar(
            SnackBar(content: Text('password_reset_success'.tr())),
          );
        } else {
          setState(() => _answerError = 'incorrect_answer'.tr());
        }
      }
    } catch (e) {
      if (!mounted) return;
      final message = friendlyErrorMessage(e);
      setState(() {
        if (_askingAnswer) {
          _answerError = message;
        } else {
          _phoneError = message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'reset_password'.tr(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: CustomColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            if (!_askingAnswer) ...[
              Text('enter_phone_to_recover'.tr()),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: _decoration('phone_hint'.tr(), error: _phoneError),
              ),
            ] else ...[
              Text(
                '${'security_question'.tr()}:',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(_question?.tr() ?? ''),
              const SizedBox(height: 12),
              TextField(
                controller: _answerController,
                decoration: _decoration(
                  'answer_placeholder'.tr(),
                  error: _answerError,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordController,
                obscureText: true,
                decoration: _decoration(
                  'new_password'.tr(),
                  error: _passwordError,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CustomColors.text,
                      side: BorderSide(color: Colors.orange.shade400),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text('cancel'.tr().toUpperCase()),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: CustomColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _askingAnswer
                                ? 'verify_answer'.tr()
                                : 'fetch_question'.tr(),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}