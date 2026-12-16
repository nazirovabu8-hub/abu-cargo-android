import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import 'widgets.dart';

/// Countries a client can pick, with the phone prefix the profile form starts with.
const countries = {
  'c_kz': '+7',
  'c_uz': '+998',
  'c_kg': '+996',
  'c_tj': '+992',
  'c_ru': '+7',
  'c_cn': '+86',
  'c_other': '+',
};

/// What the client chose on the registration page; the profile form reads it
/// after the Gmail sign-in and saves it with the profile.
class RegistrationDraft {
  static String? country; // a key of [countries]
  static String? city;
  static void clear() => country = city = null;
}

/// Registration: 1) country, 2) city, 3) Gmail account. After the Gmail
/// sign-in the usual profile form asks name and phone.
class RegisterScreen extends StatefulWidget {
  final Future<void> Function() signInWithGmail;
  const RegisterScreen({super.key, required this.signInWithGmail});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  String? _country = RegistrationDraft.country;
  late final _city = TextEditingController(text: RegistrationDraft.city ?? '');
  bool _busy = false;

  Future<void> _gmail() async {
    if (!_form.currentState!.validate()) return;
    RegistrationDraft.country = _country;
    RegistrationDraft.city = _city.text.trim();
    setState(() => _busy = true);
    await widget.signInWithGmail();
    if (!mounted) return;
    setState(() => _busy = false);
    // Signed in: close this page, the app moves on to the name and phone form.
    if (Navigator.canPop(context) && FirebaseAuth.instance.currentUser != null) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('reg_title'))),
      body: PageBody(
        maxWidth: 480,
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(tr('reg_country'), style: const TextStyle(fontWeight: FontWeight.bold, color: Brand.blueDark)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: const Key('reg_country'),
              initialValue: _country,
              decoration: InputDecoration(labelText: tr('country')),
              items: [for (final c in countries.keys) DropdownMenuItem(value: c, child: Text(tr(c)))],
              onChanged: (v) => setState(() => _country = v),
              validator: (v) => v == null ? tr('required') : null,
            ),
            const SizedBox(height: 20),
            Text(tr('reg_city'), style: const TextStyle(fontWeight: FontWeight.bold, color: Brand.blueDark)),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('reg_city'),
              controller: _city,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('city')),
              validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null,
            ),
            const SizedBox(height: 20),
            Text(tr('reg_gmail'), style: const TextStyle(fontWeight: FontWeight.bold, color: Brand.blueDark)),
            const SizedBox(height: 4),
            Text(tr('reg_gmail_note'), style: const TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('reg_gmail'),
              onPressed: _busy ? null : _gmail,
              icon: _busy
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.mail_outline),
              label: Text(tr('reg_gmail_btn')),
            ),
          ]),
        ),
      ),
    );
  }
}
