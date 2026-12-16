import 'dart:async';

import 'package:abu_cargo/core/models.dart';
import 'package:abu_cargo/screens/ad_banner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ads = [Ad(title: 'AAA'), Ad(title: 'BBB'), Ad(title: 'CCC')];

Future<void> open(WidgetTester t) async {
  final c = StreamController<List<Ad>>();
  await t.pumpWidget(MaterialApp(home: Scaffold(body: AdPanel(key: UniqueKey(), ads: c.stream))));
  c.add(ads);
  await t.pumpAndSettle();
}

String shown(WidgetTester t) =>
    ['AAA', 'BBB', 'CCC'].firstWhere((s) => t.any(find.text(s).hitTestable()));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('each entry shows the next ad', (t) async {
    await open(t);
    expect(shown(t), 'AAA');
    await t.pumpWidget(const SizedBox()); // left the screen
    await open(t);
    expect(shown(t), 'BBB');
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(shown(t), 'CCC');
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(shown(t), 'AAA');
  });

  testWidgets('changes by itself every 6 seconds', (t) async {
    await open(t);
    expect(shown(t), 'AAA');
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(shown(t), 'BBB');
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(shown(t), 'CCC');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('coming back to the app shows the next ad', (t) async {
    await open(t);
    expect(shown(t), 'AAA');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump(const Duration(minutes: 1));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(shown(t), 'BBB');
    await t.pumpWidget(const SizedBox());
  });
}
