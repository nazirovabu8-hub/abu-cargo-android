// End-to-end test of email sign-up and sign-in on a real Android device or
// emulator, against the local Firebase emulators (no real accounts are made).
//
//   firebase emulators:start --only auth,firestore
//   flutter test integration_test --dart-define=USE_EMULATOR=true
import 'dart:math';

import 'package:abu_cargo/core/i18n.dart';
import 'package:abu_cargo/main.dart' as app;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Waits until [finder] shows up (Firebase answers take a moment).
Future<void> waitFor(WidgetTester t, Finder finder, {int seconds = 30}) async {
  for (var i = 0; i < seconds * 4; i++) {
    await t.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  throw TestFailure('Not found: $finder');
}

Future<void> openEmail(WidgetTester t, {required bool register}) async {
  await waitFor(t, find.byKey(const Key('open_register')));
  await t.tap(find.byKey(Key(register ? 'open_register' : 'open_email_login')));
  await t.pumpAndSettle();
}

Future<void> fill(WidgetTester t, String email, String password, {String? repeat}) async {
  await t.enterText(find.byKey(const Key('login_email')), email);
  await t.enterText(find.byKey(const Key('login_password')), password);
  if (repeat != null) await t.enterText(find.byKey(const Key('login_password2')), repeat);
  await t.tap(find.byKey(const Key('login_go')));
}

String message(WidgetTester t) => t.widget<Text>(find.byKey(const Key('login_message'))).data ?? '';

Future<void> waitForMessage(WidgetTester t, String text) async {
  for (var i = 0; i < 120; i++) {
    await t.pump(const Duration(milliseconds: 250));
    if (message(t) == text) return;
  }
  throw TestFailure('Message was "${message(t)}", expected "$text"');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  assert(const bool.fromEnvironment('USE_EMULATOR'), 'run with --dart-define=USE_EMULATOR=true');

  final email = 'e2e${Random().nextInt(1 << 30)}@test.abucargo.kz';
  const password = 'secret123';

  testWidgets('register, fill the profile, sign out, sign in again, mistakes', (t) async {
    await app.main();
    await t.pumpAndSettle();
    await FirebaseAuth.instance.signOut();

    // --- form mistakes are caught before anything is sent
    await openEmail(t, register: true);
    await fill(t, 'not-an-email', password, repeat: password);
    await t.pump();
    expect(message(t), tr('email_invalid'));
    await fill(t, email, '123', repeat: '123');
    await t.pump();
    expect(message(t), tr('pass_short'));
    await fill(t, email, password, repeat: 'other123');
    await t.pump();
    expect(message(t), tr('pass_mismatch'));

    // --- registration → profile form
    await fill(t, email, password, repeat: password);
    await waitFor(t, find.text(tr('profile_title')));
    expect(FirebaseAuth.instance.currentUser?.email, email);
    await t.enterText(find.widgetWithText(TextFormField, tr('name')), 'Тест Тестов');
    await t.enterText(find.widgetWithText(TextFormField, tr('phone')), '+7 701 555 1234');
    await t.tap(find.widgetWithText(FilledButton, tr('continue')));
    // client app with the new client code (first name in Latin + last 4 digits)
    await waitFor(t, find.text(tr('tab_tracks')));
    await t.tap(find.text(tr('tab_profile')).last);
    await waitFor(t, find.textContaining('TEST1234'));

    // --- sign out and back in with the same email
    await t.tap(find.text(tr('logout')));
    await openEmail(t, register: false);
    await fill(t, email, 'wrong-pass');
    await waitForMessage(t, tr('email_bad'));
    await fill(t, email, password);
    await waitFor(t, find.text(tr('tab_tracks')));
    expect(find.text(tr('profile_title')), findsNothing); // profile is kept

    // --- the same email cannot be registered twice
    await FirebaseAuth.instance.signOut();
    await openEmail(t, register: true);
    await fill(t, email, password, repeat: password);
    await waitForMessage(t, tr('email_used'));

    // --- forgotten password
    await t.tap(find.byKey(const Key('login_switch')));
    await t.pump();
    await t.enterText(find.byKey(const Key('login_email')), email);
    await t.tap(find.byKey(const Key('login_forgot')));
    await waitForMessage(t, tr('reset_sent', {'e': email}));
  });
}
