import 'models.dart';

/// One received payment.
class CashEntry {
  final Package package;
  final bool remote;
  final DateTime? at;
  final String? by;
  final int amount;
  CashEntry({required this.package, required this.remote, this.at, this.by, required this.amount});
}

/// Money received in a period. Every payment counts once, on the day the money
/// came in: cash when the goods were handed over, remote on the payment day
/// (a remotely paid parcel handed over later is not counted again).
class CashReport {
  final List<CashEntry> entries;
  CashReport(this.entries);

  factory CashReport.from({required List<Package> issued, required List<Package> paid}) {
    final list = <CashEntry>[
      for (final p in issued)
        if (p.status == 'issued' && !p.isPaid)
          CashEntry(package: p, remote: false, at: p.issuedAt, by: p.issuedBy, amount: p.paidAmount ?? p.price),
      for (final p in paid)
        if (p.isPaid) CashEntry(package: p, remote: true, at: p.paidAt, by: p.paidBy, amount: p.paidAmount ?? p.price),
    ]..sort((a, b) => (b.at ?? DateTime(0)).compareTo(a.at ?? DateTime(0)));
    return CashReport(list);
  }

  int get cash => entries.where((e) => !e.remote).fold(0, (a, e) => a + e.amount);
  int get remote => entries.where((e) => e.remote).fold(0, (a, e) => a + e.amount);
  int get total => cash + remote;

  /// Employee uid → (cash, remote).
  Map<String, (int, int)> get byStaff {
    final out = <String, (int, int)>{};
    for (final e in entries) {
      final key = e.by ?? '';
      final (c, r) = out[key] ?? (0, 0);
      out[key] = e.remote ? (c, r + e.amount) : (c + e.amount, r);
    }
    return out;
  }
}

/// Start of a calendar day in Kazakhstan (UTC+5) as a UTC moment.
DateTime kzDayStart(int year, int month, int day) =>
    DateTime.utc(year, month, day).subtract(const Duration(hours: 5));

/// Today's date in Kazakhstan, as a plain UTC date.
DateTime kzToday([DateTime? now]) {
  final t = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 5));
  return DateTime.utc(t.year, t.month, t.day);
}
