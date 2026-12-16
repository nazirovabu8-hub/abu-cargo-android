import 'package:abu_cargo/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

// Kazakhstan local time (UTC+5). 2026-11-23 is a Monday.
DateTime kz(int day, int hour) => DateTime.utc(2026, 11, day, hour).subtract(const Duration(hours: 5));

Package readyAt(DateTime t) => Package(
      id: 'p',
      owner: 'o',
      ownerCode: 'ABU5055',
      ownerName: 'A',
      tracks: const [],
      kg: 1,
      price: 1700,
      status: 'ready',
      readyAt: t,
    );

void main() {
  test('paid package is never overdue', () {
    final p = Package(
      id: 'p',
      owner: 'o',
      ownerCode: 'ABU5055',
      ownerName: 'A',
      tracks: const [],
      kg: 1,
      price: 1700,
      status: 'ready',
      readyAt: kz(23, 14),
      paidAt: kz(24, 9),
    );
    expect(p.isPaid, isTrue);
    expect(p.isOverdue(kz(30, 12), 4), isFalse);
  });

  for (final ready in [kz(23, 14), kz(23, 22), kz(24, 2)]) {
    test('ready at $ready: Tuesday is day 1, Friday is the last day', () {
      final p = readyAt(ready);
      expect(p.daysWaiting(kz(24, 10)), 1);
      expect(p.daysWaiting(kz(27, 10)), 4);
      expect(p.isOverdue(kz(27, 10), 4), isFalse);
      expect(p.isOverdue(kz(27, 14), 4), isFalse);
      expect(p.isOverdue(kz(27, 15), 4), isTrue);
      expect(p.isOverdue(kz(28, 9), 4), isTrue);
    });
  }
}
