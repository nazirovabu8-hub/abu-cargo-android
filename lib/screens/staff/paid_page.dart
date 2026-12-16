import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';

/// Remote payments (admin only): who paid, when, how much and where the goods
/// lie. "На складе" = paid and still waiting; "Выдано" = paid and handed over
/// during the last 30 days.
class PaidPage extends StatefulWidget {
  const PaidPage({super.key});
  @override
  State<PaidPage> createState() => _PaidPageState();
}

class _PaidPageState extends State<PaidPage> {
  late final Stream<List<Package>> _ready = Repo.i.watchReady();
  late final Stream<List<Package>> _recent =
      Repo.i.watchPaidSince(DateTime.now().subtract(const Duration(days: 30)));
  int _tab = 0;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Package>>(
      stream: _ready,
      builder: (context, readySnap) => StreamBuilder<List<Package>>(
        stream: _recent,
        builder: (context, recentSnap) {
          final error = readySnap.error ?? recentSnap.error;
          if (error != null) return EmptyView('${tr('error')}: $error');
          if (!readySnap.hasData || !recentSnap.hasData) return const Center(child: CircularProgressIndicator());

          int newest(Package a, Package b) => (b.paidAt ?? DateTime(0)).compareTo(a.paidAt ?? DateTime(0));
          final waiting = readySnap.data!.where((p) => p.isPaid).toList()..sort(newest);
          final issued = recentSnap.data!.where((p) => p.status == 'issued').toList()..sort(newest);
          final q = _q.toUpperCase();
          final list = (_tab == 0 ? waiting : issued)
              .where((p) => q.isEmpty || '${p.ownerCode} ${p.ownerName} ${p.listNo}'.toUpperCase().contains(q))
              .toList();
          final total = list.fold<int>(0, (a, b) => a + b.price);

          return PageBody(
            maxWidth: 760,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 0, label: Text('${tr('paid_in_wh')} (${waiting.length})')),
                    ButtonSegment(value: 1, label: Text('${tr('pickup_done')} (${issued.length})')),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) => setState(() => _tab = s.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('search'),
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _q = v.trim()),
                ),
              ),
              if (_tab == 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(tr('paid_30d'), style: const TextStyle(fontSize: 12, color: Brand.textMuted)),
                ),
              Expanded(
                child: list.isEmpty
                    ? EmptyView(tr('paid_empty'), icon: Icons.payments_outlined)
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: Brand.line),
                        itemBuilder: (context, i) => _PaidRow(p: list[i]),
                      ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Brand.line))),
                child: Text(tr('list_total', {'n': list.length, 'sum': money(total)}),
                    textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _PaidRow extends StatelessWidget {
  final Package p;
  const _PaidRow({required this.p});

  @override
  Widget build(BuildContext context) {
    final place = p.place.isEmpty ? '${p.pieces}' : p.place;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(children: [
        SizedBox(width: 42, child: Text('${p.listNo}', style: const TextStyle(color: Brand.textMuted))),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.ownerCode, style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
            Text('${p.ownerName} · ${dateStr(p.paidAt)}',
                style: const TextStyle(fontSize: 12, color: Brand.textMuted), overflow: TextOverflow.ellipsis),
          ]),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 46, child: Text(place)),
        SizedBox(
          width: 84,
          child: Text('${money(p.price)} ₸',
              textAlign: TextAlign.right, style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
