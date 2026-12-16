import 'package:abu_cargo/core/i18n.dart';
import 'package:abu_cargo/screens/login.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('login screen opens the email sign-in dialog', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.text(tr('login_email')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_email')), findsOneWidget);
    expect(find.byKey(const Key('login_password')), findsOneWidget);
    // Empty fields: nothing is sent, the dialog stays open.
    await tester.tap(find.widgetWithText(FilledButton, tr('login_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(EmailLoginDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration asks to repeat the password and checks the form', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.tap(find.byKey(const Key('open_register')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_password2')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('login_email')), 'a@b.kz');
    await tester.enterText(find.byKey(const Key('login_password')), 'secret1');
    await tester.enterText(find.byKey(const Key('login_password2')), 'secret2');
    await tester.tap(find.byKey(const Key('login_go')));
    await tester.pump();
    expect(find.text(tr('pass_mismatch')), findsOneWidget);
    // switch to sign-in: the repeat field goes away
    await tester.tap(find.byKey(const Key('login_switch')));
    await tester.pump();
    expect(find.byKey(const Key('login_password2')), findsNothing);
    expect(find.byKey(const Key('login_forgot')), findsOneWidget);
  });

  test('form check', () {
    expect(emailFormError(email: 'x', password: 'secret1'), tr('email_invalid'));
    expect(emailFormError(email: 'a@b.kz', password: '123'), tr('pass_short'));
    expect(emailFormError(email: 'a@b.kz', password: 'secret1', repeat: 'x'), tr('pass_mismatch'));
    expect(emailFormError(email: ' a@b.kz ', password: 'secret1', repeat: 'secret1'), isNull);
  });

  test('wrong password gives a short message', () {
    expect(authErrorText(FirebaseAuthException(code: 'email-already-in-use')), tr('email_used'));
    expect(authErrorText(FirebaseAuthException(code: 'weak-password')), tr('pass_short'));
    expect(authErrorText(FirebaseAuthException(code: 'invalid-credential')), tr('email_bad'));
    expect(authErrorText(FirebaseAuthException(code: 'network-request-failed')), contains(tr('no_net')));
    expect(authErrorText(FirebaseAuthException(code: 'internal-error', message: 'odd')), contains('odd'));
  });
}
