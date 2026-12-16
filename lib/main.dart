import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n.dart';
import 'core/theme.dart';
import 'firebase_options.dart';
import 'screens/gate.dart';

const useEmulator = bool.fromEnvironment('USE_EMULATOR');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Lang.instance.load();
  Object? initError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    if (useEmulator) {
      final host = kIsWeb ? 'localhost' : '10.0.2.2';
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    }
  } catch (e) {
    initError = e;
  }
  runApp(AbuCargoApp(initError: initError));
}

class AbuCargoApp extends StatelessWidget {
  final Object? initError;
  const AbuCargoApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: Lang.instance,
      builder: (context, lang, _) => MaterialApp(
        key: ValueKey(lang),
        title: 'Abu Cargo',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: initError == null ? const Gate() : _NotConfigured(error: initError!),
      ),
    );
  }
}

class _NotConfigured extends StatelessWidget {
  final Object error;
  const _NotConfigured({required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/logo.png', width: 260),
            const SizedBox(height: 24),
            Text(tr('not_configured'), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('$error', style: const TextStyle(fontSize: 11, color: Colors.grey), textAlign: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}
