import 'package:material_ui/material_ui.dart';

import '../../core/cash.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';

/// Daily cash report (admin only): cash, remote payments, who received what.
class CashPage extends StatefulWidget {
  const CashPage({super.key});
  @override
  State<CashPage> createState() => _CashPageState();
}

class _CashPageState extends State<CashPage> {
  late DateTime _day = kzToday();
  late Stream<List<Package>> _issued;
  late Stream<List<Package>> _paid;
  final _names = <String, String>{};
  final _asked = <String>{};

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  void _subscribe() {
    final from = kzDayStart(_day.year, _day.month, _day.day);
    final to = from.add(const Duration(days: 1));
    _issued = Repo.i.watchByTimeRange('issuedAt', from, to);
    _paid = Repo.i.watchByTimeRange('paidAt', from, to);
  }

  void _go(DateTime d) => setState(() {
        _day = d;
        _subscribe();
      });

  void _loadNames(Iterable<String> ids) {
    for (final id in ids.where((e) => e.isNotEmpty && _asked.add(e))) {
      Repo.i.getUser(id).then((u) {
        if (mounted && u != null) setState(() => _names[id] = u.name);
      }).catchError((_) {});
    }
  }

  String _dayText(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  String _timeText(DateTime? t) {
    if (t == null) return '—';
    final k = t.toUtc().add(const Duration(hours: 5));
    return '${k.hour.toString().padLeft(2, '0')}:${k.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final today = kzToday();
    final isToday = _day == today;
    return PageBody(
      maxWidth: 760,
      child: StreamBuilder<List<Package>>(
        stream: _issued,
        builder: (context, issuedSnap) => StreamBuilder<List<Package>>(
          stream: _paid,
          builder: (context, paidSnap) {
            final error = issuedSnap.error ?? paidSnap.error;
            final loading = !issuedSnap.hasData || !paidSnap.hasData;
            final report = CashReport.from(issued: issuedSnap.data ?? const [], paid: paidSnap.data ?? const []);
            final staff = report.byStaff;
            if (!loading) _loadNames(staff.keys);
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(children: [
                IconButton(
                  onPressed: () => _go(_day.subtract(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(isToday ? '${tr('today')}, ${_dayText(_day)}' : _dayText(_day),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                ),
                IconButton(
                  onPressed: isToday ? null : () => _go(_day.add(const Duration(days: 1))),
                  icon: const Icon(Icons.chevron_right),
                ),
                if (!isToday) TextButton(onPressed: () => _go(today), child: Text(tr('today'))),
              ]),
              const SizedBox(height: 6),
              if (error != null)
                EmptyView('${tr('error')}: $error')
              else if (loading)
                const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
              else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Brand.blue, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('cash_total'), style: const TextStyle(color: Brand.headerSub)),
                    Text('${money(report.total)} ₸',
                        style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: _Tile(tr('cash_cash'), report.cash, Icons.payments_outlined)),
                  const SizedBox(width: 8),
                  Expanded(child: _Tile(tr('cash_remote'), report.remote, Icons.phone_android)),
                ]),
                if (report.entries.isEmpty)
                  EmptyView(tr('cash_empty'), icon: Icons.point_of_sale)
                else ...[
                  _Head(tr('cash_staff')),
                  for (final e in staff.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: Row(children: [
                        Expanded(child: Text(_names[e.key] ?? '—', overflow: TextOverflow.ellipsis)),
                        Text('${tr('cash_cash')}: ${money(e.value.$1)}  ·  ${tr('cash_remote')}: ${money(e.value.$2)} ₸',
                            style: const TextStyle(fontSize: 12, color: Brand.textSoft)),
                      ]),
                    ),
                  _Head('${tr('cash_ops')} (${report.entries.length})'),
                  for (final e in report.entries)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Brand.line))),
                      child: Row(children: [
                        SizedBox(
                            width: 48,
                            child: Text(_timeText(e.at), style: const TextStyle(fontSize: 12, color: Brand.textMuted))),
                        Icon(e.remote ? Icons.phone_android : Icons.payments_outlined,
                            size: 16, color: e.remote ? Brand.blue : Brand.green),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('№${e.package.listNo} · ${e.package.ownerCode}',
                              style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                        ),
                        Text('${money(e.amount)} ₸', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                ],
              ],
            ]);
          },
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  final String text;
  const _Head(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.textSoft)),
      );
}

class _Tile extends StatelessWidget {
  final String label;
  final int amount;
  final IconData icon;
  const _Tile(this.label, this.amount, this.icon);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Brand.line),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon, size: 16, color: Brand.textMuted),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Brand.textMuted)),
          ]),
          const SizedBox(height: 4),
          Text('${money(amount)} ₸', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        ]),
      );
}
