import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import 'register.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _busy = false;

  /// The web OAuth client of the abu-cargo project: Google issues the ID token for it.
  static const _webClientId = '66372527238-g2ga4n6jtonm5pbs602cl4hcrvdjnqtk.apps.googleusercontent.com';
  static Future<void>? _init;

  Future<void> _googleSignIn() async {
    final google = GoogleSignIn.instance;
    await (_init ??= google.initialize(serverClientId: _webClientId));
    await google.signOut(); // always show the account picker
    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) throw StateError('Google returned no ID token');
    await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
  }

  Future<void> _google() async {
    setState(() => _busy = true);
    try {
      final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(provider);
      } else {
        // Android: the phone's own Google account picker. Firebase's browser flow
        // (signInWithProvider) fails on Play builds with invalid-cert-hash.
        await _googleSignIn();
      }
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled && mounted) {
        showMsg(context, '${tr('error')}: ${e.description ?? e.code.name}');
      }
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Align(alignment: Alignment.centerRight, child: LangPicker()),
                const SizedBox(height: 24),
                Image.asset('assets/logo.png', height: 120),
                const SizedBox(height: 32),
                Text(tr('login_title'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Brand.blueDark)),
                const SizedBox(height: 8),
                Text(tr('login_sub'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 40),
                if (const bool.fromEnvironment('USE_EMULATOR')) ...[
                  // Local testing only: the auth emulator accepts unsigned Google tokens.
                  TextField(
                    key: const Key('emu_email'),
                    decoration: const InputDecoration(labelText: 'Test email (emulator)'),
                    onSubmitted: (email) async {
                      try {
                        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(
                          idToken: '{"sub":"${email.hashCode.abs()}","email":"$email","email_verified":true,'
                              '"name":"${email.split('@').first}"}',
                        ));
                      } catch (e) {
                        if (context.mounted) showMsg(context, '$e');
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton.icon(
                  onPressed: _busy ? null : _google,
                  icon: _busy
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.login),
                  label: Text(tr('login_google')),
                ),
                const SizedBox(height: 12),
                const SizedBox(height: 4),
                OutlinedButton(
                  key: const Key('open_register'),
                  // 1) country, 2) city, 3) Gmail; then the profile form asks name and phone.
                  onPressed: _busy
                      ? null
                      : () => Navigator.push(context,
                          MaterialPageRoute<void>(builder: (_) => RegisterScreen(signInWithGmail: _google))),
                  child: Text(tr('register'), textAlign: TextAlign.center),
                ),
                const SizedBox(height: 12),
                Text(tr('reg_hint'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 13)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Short texts for the usual email/password mistakes; other errors are shown as they are.
String authErrorText(FirebaseAuthException e) => switch (e.code) {
      'invalid-credential' || 'wrong-password' || 'user-not-found' || 'INVALID_LOGIN_CREDENTIALS' => tr('email_bad'),
      'invalid-email' => tr('email_invalid'),
      'email-already-in-use' => tr('email_used'),
      'weak-password' => tr('pass_short'),
      'too-many-requests' => tr('too_many'),
      'network-request-failed' => '${tr('error')}: ${tr('no_net')}',
      _ => '${tr('error')}: ${e.message ?? e.code}',
    };

/// Checks the form before anything is sent; null = fine.
String? emailFormError({required String email, required String password, String? repeat}) {
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) return tr('email_invalid');
  if (password.length < 6) return tr('pass_short');
  if (repeat != null && repeat != password) return tr('pass_mismatch');
  return null;
}

/// Email + password: sign in, register a new account, or reset a forgotten
/// password. After registering the client fills in the usual profile form.
class EmailLoginDialog extends StatefulWidget {
  final bool register;
  const EmailLoginDialog({super.key, this.register = false});
  @override
  State<EmailLoginDialog> createState() => _EmailLoginDialogState();
}

class _EmailLoginDialogState extends State<EmailLoginDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  late bool _register = widget.register;
  bool _busy = false;
  bool _hidden = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    final email = _email.text.trim();
    final bad = emailFormError(email: email, password: _password.text, repeat: _register ? _repeat.text : null);
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_register) {
        await auth.createUserWithEmailAndPassword(email: email, password: _password.text);
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: _password.text);
      }
      if (mounted) Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = authErrorText(e));
    } catch (e) {
      if (mounted) setState(() => _error = '${tr('error')}: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (emailFormError(email: email, password: '------') != null) {
      setState(() => _error = tr('email_invalid'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) setState(() => _info = tr('reset_sent', {'e': email}));
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eye = IconButton(
      tooltip: tr('password'),
      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
      onPressed: () => setState(() => _hidden = !_hidden),
    );
    return AlertDialog(
      title: Text(_register ? tr('register_title') : tr('login_email')),
      content: SingleChildScrollView(
        child: AutofillGroup(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              key: const Key('login_email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: tr('email')),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('login_password'),
              controller: _password,
              obscureText: _hidden,
              autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
              textInputAction: _register ? TextInputAction.next : TextInputAction.done,
              decoration: InputDecoration(
                labelText: tr('password'),
                helperText: _register ? tr('pass_short') : null,
                suffixIcon: eye,
              ),
              onSubmitted: (_) => _register ? null : _go(),
            ),
            if (_register) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('login_password2'),
                controller: _repeat,
                obscureText: _hidden,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(labelText: tr('password2')),
                onSubmitted: (_) => _go(),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              _error ?? _info ?? (_register ? tr('register_hint') : tr('email_hint')),
              key: const Key('login_message'),
              style: TextStyle(
                  fontSize: 13, color: _error != null ? Brand.red : (_info != null ? Brand.green : Colors.black54)),
            ),
            Wrap(alignment: WrapAlignment.center, children: [
              TextButton(
                key: const Key('login_switch'),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _register = !_register;
                          _error = null;
                          _info = null;
                        }),
                child: Text(_register ? tr('have_account') : tr('register')),
              ),
              if (!_register)
                TextButton(key: const Key('login_forgot'), onPressed: _busy ? null : _forgot, child: Text(tr('forgot'))),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(tr('cancel'))),
        FilledButton(
          key: const Key('login_go'),
          onPressed: _busy ? null : _go,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_register ? tr('register_btn') : tr('login_btn')),
        ),
      ],
    );
  }
}

/// Asks for the password again before an email account is deleted.
class PasswordDialog extends StatefulWidget {
  const PasswordDialog({super.key});
  @override
  State<PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<PasswordDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('del_password')),
      content: TextField(
        controller: _password,
        obscureText: true,
        autofocus: true,
        decoration: InputDecoration(labelText: tr('password')),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Brand.red),
          onPressed: () => Navigator.pop(context, _password.text),
          child: Text(tr('del_account')),
        ),
      ],
    );
  }
}
