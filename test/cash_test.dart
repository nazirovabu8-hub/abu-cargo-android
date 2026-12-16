import 'package:abu_cargo/core/cash.dart';
import 'package:abu_cargo/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

Package pkg(String id, int price, String status, {DateTime? issuedAt, DateTime? paidAt, int? paid, String? by}) => Package(
      id: id,
      owner: 'o',
      ownerCode: 'C$id',
      ownerName: 'N',
      tracks: const [],
      kg: 1,
      price: price,
      status: status,
      issuedAt: issuedAt,
      paidAt: paidAt,
      paidAmount: paid,
      issuedBy: by,
      paidBy: by,
    );

void main() {
  final t = DateTime.utc(2026, 11, 23, 6);

  test('cash and remote are separate and each payment counts once', () {
    final remoteThenIssued = pkg('r', 2000, 'issued', issuedAt: t, paidAt: t, paid: 2000, by: 'a');
    final r = CashReport.from(
      issued: [pkg('c', 1000, 'issued', issuedAt: t, paid: 1000, by: 'b'), remoteThenIssued],
      paid: [remoteThenIssued, pkg('w', 500, 'ready', paidAt: t, paid: 500, by: 'a')],
    );
    expect(r.cash, 1000);
    expect(r.remote, 2500);
    expect(r.total, 3500);
    expect(r.byStaff['a'], (0, 2500));
    expect(r.byStaff['b'], (1000, 0));
  });

  test('sold goods bring no money', () {
    final r = CashReport.from(issued: [pkg('s', 900, 'sold', issuedAt: t)], paid: const []);
    expect(r.total, 0);
  });

  test('a later price edit does not change the received amount', () {
    final r = CashReport.from(issued: const [], paid: [pkg('e', 3000, 'ready', paidAt: t, paid: 2000)]);
    expect(r.remote, 2000);
  });

  test('Kazakhstan day boundaries', () {
    expect(kzDayStart(2026, 11, 23), DateTime.utc(2026, 11, 22, 19));
    expect(kzToday(DateTime.utc(2026, 11, 22, 19, 30)), DateTime.utc(2026, 11, 23));
    expect(kzToday(DateTime.utc(2026, 11, 22, 18, 59)), DateTime.utc(2026, 11, 22));
  });
}
