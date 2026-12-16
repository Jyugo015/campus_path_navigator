import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';

class PasswordResetDialog extends StatefulWidget {
  const PasswordResetDialog({
    super.key,
    required this.initialId,
    required this.initialRole,
    this.sendReset = AuthService.sendPasswordResetEmail,
  });

  final String initialId;
  final String initialRole;
  final Future<void> Function(String email) sendReset;

  @override
  State<PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<PasswordResetDialog> {
  late String _id = widget.initialId;
  late String _role = widget.initialRole;
  bool _sending = false;
  bool _submitted = false;
  String? _error;

  bool get _valid => _id.isNotEmpty && !RegExp(r'[@\s]').hasMatch(_id);
  String get _email => AuthService.toEmail(_id, _role);

  Future<void> _send() async {
    if (_sending || _submitted) return;
    if (!_valid) {
      setState(() => _error = 'Enter your UM ID without the email domain.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    String? error;
    const fallback = 'Could not send the reset link. Please try again.';
    try {
      await widget.sendReset(_email);
    } on FirebaseAuthException catch (e) {
      error = switch (e.code) {
        // Give the same response whether or not the account exists.
        'user-not-found' || 'user-disabled' => null,
        'invalid-email' => 'Check your UM ID and try again.',
        'network-request-failed' =>
          'Check your internet connection and try again.',
        'too-many-requests' => 'Too many attempts. Please try again later.',
        _ => fallback,
      };
    } catch (_) {
      error = fallback;
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _submitted = error == null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(_submitted ? 'Check your email' : 'Reset password'),
      content: _submitted
          ? Text(
              'If an account exists for $_email, you will receive a link '
              'to reset your UM Nav password. Check your spam folder too.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Confirm your role and UM ID to receive a reset link.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'User Role'),
                  items: [
                    for (final role in ['Student', 'Staff'])
                      DropdownMenuItem(value: role, child: Text(role)),
                  ],
                  onChanged: _sending
                      ? null
                      : (role) => setState(() {
                          _role = role!;
                          _error = null;
                        }),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: widget.initialId,
                  enabled: !_sending,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'UM ID'),
                  onChanged: (value) => setState(() {
                    _id = value.trim();
                    _error = null;
                  }),
                  onFieldSubmitted: (_) => _send(),
                ),
                if (_valid) ...[
                  const SizedBox(height: 12),
                  Text('Send to: $_email'),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
      actions: [
        if (_submitted)
          TextButton(
            onPressed: () => Navigator.pop(context, (_id, _role)),
            child: const Text('Back to Login'),
          )
        else ...[
          TextButton(
            onPressed: _sending ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: Text(_sending ? 'Sending...' : 'Send reset link'),
          ),
        ],
      ],
    );
  }
}
