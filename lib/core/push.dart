import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'repo.dart';

/// Asks for notification permission and stores this device's FCM token on the
/// user profile so the server can send push messages. Android/iOS only.
Future<void> registerPush(GlobalKey<ScaffoldMessengerState>? messenger) async {
  if (kIsWeb || const bool.fromEnvironment('USE_EMULATOR')) return;
  try {
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    // Classic FCM registration token: what firebase-admin sendEachForMulticast expects.
    // (The newer register()/onRegistered API yields an installation ID instead.)
    // ignore: deprecated_member_use
    final token = await fm.getToken();
    if (token != null) await Repo.i.addFcmToken(token);
    // ignore: deprecated_member_use
    fm.onTokenRefresh.listen((t) => Repo.i.addFcmToken(t));
    // While the app is open Android does not show the notification itself.
    FirebaseMessaging.onMessage.listen((m) {
      final n = m.notification;
      if (n == null) return;
      messenger?.currentState?.showSnackBar(SnackBar(
        content: Text('${n.title ?? ''}\n${n.body ?? ''}'),
        duration: const Duration(seconds: 6),
      ));
    });
  } catch (e) {
    debugPrint('push setup failed: $e');
  }
}
