import 'package:abu_cargo/core/models.dart';
import 'package:abu_cargo/screens/ad_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('ad card fits on a small phone', (t) async {
    t.view.physicalSize = const Size(320, 200);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 132,
            child: AdCard(
              ad: Ad(
                title: 'Скидка 10% на доставку из Китая до конца месяца',
                text: 'Привезём ваш товар быстро и надёжно. Звоните и пишите в WhatsApp, ответим на все вопросы в течение часа!',
                link: '+7 777 123 45 67',
                button: 'Написать в WhatsApp',
              ),
              index: 2,
              total: 8,
            ),
          ),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
    expect(find.text('Написать в WhatsApp'), findsOneWidget);
  });

  testWidgets('ad with a picture fits on a small phone', (t) async {
    t.view.physicalSize = const Size(320, 260);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 190,
            child: AdCard(
              ad: const Ad(
                title: 'Скидка 10% на доставку из Китая до конца месяца',
                text: 'Привезём ваш товар быстро и надёжно. Звоните и пишите в WhatsApp, ответим на все вопросы!',
                link: '+7 777 123 45 67',
                button: 'Написать в WhatsApp',
              ),
              mediaOverride: Container(color: Colors.amber),
              index: 1,
              total: 4,
            ),
          ),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
  });
}
