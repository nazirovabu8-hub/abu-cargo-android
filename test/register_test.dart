import 'package:abu_cargo/core/i18n.dart';
import 'package:abu_cargo/screens/register.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('registration asks country, city, then opens Gmail', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    var gmailOpened = 0;
    await tester.pumpWidget(MaterialApp(
      home: RegisterScreen(signInWithGmail: () async => gmailOpened++),
    ));
    expect(find.text(tr('reg_country')), findsOneWidget);
    expect(find.text(tr('reg_city')), findsOneWidget);
    expect(find.text(tr('reg_gmail')), findsOneWidget);

    // Nothing filled: Gmail is not opened.
    await tester.tap(find.byKey(const Key('reg_gmail')));
    await tester.pump();
    expect(gmailOpened, 0);
    expect(find.text(tr('required')), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('reg_country')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('c_uz')).last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reg_city')), 'Ташкент');
    await tester.tap(find.byKey(const Key('reg_gmail')));
    await tester.pumpAndSettle();
    expect(gmailOpened, 1);
    expect(RegistrationDraft.country, 'c_uz');
    expect(RegistrationDraft.city, 'Ташкент');
    expect(countries['c_uz'], '+998');
  });
}
