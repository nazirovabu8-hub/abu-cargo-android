import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/client_code.dart';
import '../core/i18n.dart';
import '../core/repo.dart';
import '../core/theme.dart';
import 'widgets.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});
  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: FirebaseAuth.instance.currentUser?.displayName ?? '');
  final _phone = TextEditingController(text: '+7');
  bool _busy = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await Repo.i.createProfile(name: _name.text, phone: _phone.text, lang: Lang.instance.value);
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('profile_title')),
        actions: [
          IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout)),
        ],
      ),
      body: PageBody(
        maxWidth: 480,
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Text(tr('language')),
            const SizedBox(height: 8),
            LangPicker(onChanged: (_) => setState(() {})),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: tr('name')),
              onChanged: (_) => setState(() {}),
              validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('phone')),
              onChanged: (_) => setState(() {}),
              validator: (v) => (v ?? '').replaceAll(RegExp(r'[^0-9]'), '').length < 10 ? tr('required') : null,
            ),
            const SizedBox(height: 16),
            // Live preview of the client code: first name in Latin + last 4 phone digits.
            if (_name.text.trim().isNotEmpty && _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length >= 10)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Brand.blueSoft, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.badge_outlined, color: Brand.blueDark),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr('client_code'), style: const TextStyle(color: Brand.blueDark))),
                  Text(baseClientCode(_name.text, _phone.text),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Brand.blueDark)),
                ]),
              ),
            const SizedBox(height: 24),
            FilledButton(onPressed: _busy ? null : _save, child: Text(tr('continue'))),
          ]),
        ),
      ),
    );
  }
}
