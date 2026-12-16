import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';

/// Weighing: "Ждут" = accepted tracks grouped by client, waiting to be weighed;
/// "Взвешено" = weighed packages waiting for pickup, numbered like the paper
/// list (70, 71 …), sortable A–Я, copyable as text for WhatsApp.
class WeighPage extends StatefulWidget {
  final AppSettings settings;
  const WeighPage({super.key, required this.settings});
  @override
  State<WeighPage> createState() => _WeighPageState();
}

enum _Sort { az, number }

class _WeighPageState extends State<WeighPage> {
  late final Stream<List<Track>> _accepted = Repo.i.watchAccepted();
  late final Stream<List<Package>> _ready = Repo.i.watchReady();
  int _tab = 0;
  _Sort _sort = _Sort.az;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Track>>(
      stream: _accepted,
      builder: (context, accSnap) {
        return StreamBuilder<List<Package>>(
          stream: _ready,
          builder: (context, readySnap) {
            final accepted = accSnap.data ?? const <Track>[];
            final ready = readySnap.data ?? const <Package>[];
            final byOwner = <String, List<Track>>{};
            var noOwner = 0;
            for (final t in accepted) {
              if (t.owner == null) {
                noOwner++;
              } else {
                byOwner.putIfAbsent(t.owner!, () => []).add(t);
              }
            }
            final groups = byOwner.values.toList()..sort((a, b) => a.first.ownerCode.compareTo(b.first.ownerCode));
            return PageBody(
              maxWidth: 760,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 0, label: Text('${tr('w_pending')} (${groups.length})')),
                      ButtonSegment(value: 1, label: Text('${tr('w_done')} (${ready.length})')),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                ),
                Expanded(
                  child: _tab == 0
                      ? _pending(accSnap, groups, noOwner)
                      : _WeighedList(packages: ready, sort: _sort, onSort: (s) => setState(() => _sort = s)),
                ),
              ]),
            );
          },
        );
      },
    );
  }

  Widget _pending(AsyncSnapshot<List<Track>> snap, List<List<Track>> groups, int noOwner) {
    if (snap.hasError) return EmptyView('${snap.error}');
    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
    if (groups.isEmpty && noOwner == 0) return EmptyView(tr('weigh_empty'), icon: Icons.scale);
    return ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 24), children: [
      if (noOwner > 0)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: Brand.orangeBg, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            const Icon(Icons.help_outline, color: Brand.orange, size: 18),
            const SizedBox(width: 8),
            Text('${tr('s_unclaimed')}: $noOwner', style: const TextStyle(color: Brand.orangeText)),
          ]),
        ),
      for (final g in groups) _WeighCard(key: ValueKey(g.first.owner), tracks: g, rate: widget.settings.pricePerKg),
    ]);
  }
}

// ------------------------------------------------------------------ one client to weigh

class _WeighCard extends StatefulWidget {
  final List<Track> tracks;
  final int rate;
  const _WeighCard({super.key, required this.tracks, required this.rate});
  @override
  State<_WeighCard> createState() => _WeighCardState();
}

class _WeighCardState extends State<_WeighCard> {
  final _kg = TextEditingController();
  final _place = TextEditingController();
  final _price = TextEditingController();
  bool _priceEdited = false;
  bool _busy = false;

  double get _kgVal => double.tryParse(_kg.text.replaceAll(',', '.')) ?? 0;
  int get _pieces => widget.tracks.fold<int>(0, (a, b) => a + b.pieces);

  void _onKg(String _) {
    if (!_priceEdited) _price.text = _kgVal == 0 ? '' : (_kgVal * widget.rate).round().toString();
    setState(() {});
  }

  Future<void> _done() async {
    final price = int.tryParse(_price.text.replaceAll(' ', '')) ?? 0;
    if (_kgVal <= 0 || price <= 0) return;
    setState(() => _busy = true);
    final t = widget.tracks.first;
    try {
      final no = await Repo.i.makePackage(
        owner: t.owner!,
        ownerCode: t.ownerCode,
        ownerName: t.ownerName,
        trackCodes: widget.tracks.map((e) => e.code).toList(),
        kg: _kgVal,
        price: price,
        place: _place.text.trim().isEmpty ? '$_pieces' : _place.text.trim(),
        pieces: _pieces,
      );
      if (mounted) showMsg(context, tr('w_ready_no', {'n': no, 'c': t.ownerCode}), color: Brand.green);
    } catch (e) {
      if (mounted) {
        showMsg(context, '${tr('error')}: $e', color: Brand.red);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tracks.first;
    final ready = _kgVal > 0 && !_busy;
    InputDecoration dec(String label, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, isDense: true, contentPadding: const EdgeInsets.fromLTRB(10, 10, 6, 10));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Brand.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(t.ownerCode, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Brand.blueDark)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t.ownerName,
                style: const TextStyle(color: Brand.textMuted), overflow: TextOverflow.ellipsis),
          ),
          Text('${tr('tracks_n', {'n': widget.tracks.length})} · ${tr('pcs', {'n': _pieces})}',
              style: const TextStyle(fontSize: 12, color: Brand.textMuted)),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final x in widget.tracks)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(border: Border.all(color: Brand.line), borderRadius: BorderRadius.circular(999)),
              child: Text(x.pieces > 1 ? '${x.code} ×${x.pieces}' : x.code,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Brand.textSoft)),
            ),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: _kg,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: dec(tr('weigh_kg')),
              onChanged: _onKg,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 3,
            child: TextField(
              controller: _place,
              textCapitalization: TextCapitalization.characters,
              decoration: dec(tr('w_place'), hint: '$_pieces'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 4,
            child: TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              decoration: dec(tr('weigh_price')),
              onChanged: (_) => setState(() => _priceEdited = true),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            tooltip: tr('weigh_done'),
            style: IconButton.styleFrom(
              backgroundColor: Brand.green,
              disabledBackgroundColor: Brand.tile,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              minimumSize: const Size(44, 44),
            ),
            onPressed: ready ? _done : null,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check, color: Colors.white),
          ),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------------ weighed list

/// One line of the copied list, in the paper format: "70.FERUZA2007.....3.....602ТГ".
String listLine(Package p) =>
    '${p.listNo}.${p.ownerCode}.....${p.place.isEmpty ? p.pieces : p.place}.....${p.isPaid ? tr('paid').toUpperCase() : '${p.price}ТГ'}';

List<Package> _sortPackages(List<Package> list, _Sort sort) {
  final out = [...list];
  if (sort == _Sort.az) {
    out.sort((a, b) {
      final c = a.ownerCode.compareTo(b.ownerCode);
      return c != 0 ? c : a.listNo.compareTo(b.listNo);
    });
  } else {
    out.sort((a, b) => a.listNo.compareTo(b.listNo));
  }
  return out;
}

class _WeighedList extends StatelessWidget {
  final List<Package> packages;
  final _Sort sort;
  final ValueChanged<_Sort> onSort;
  const _WeighedList({required this.packages, required this.sort, required this.onSort});

  Future<void> _copy(BuildContext context, List<Package> list) async {
    await Clipboard.setData(ClipboardData(text: list.map(listLine).join('\n')));
    if (context.mounted) showMsg(context, tr('copied', {'n': list.length}), color: Brand.green);
  }

  Future<void> _reset(BuildContext context) async {
    final ctrl = TextEditingController(text: '${await Repo.i.nextListNo()}');
    if (!context.mounted) return;
    final n = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('list_reset')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: tr('list_next_no')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, int.tryParse(ctrl.text.trim())), child: Text(tr('save'))),
        ],
      ),
    );
    if (n == null || n < 1) return;
    await Repo.i.resetListNo(n);
    if (context.mounted) showMsg(context, tr('saved'), color: Brand.green);
  }

  Future<void> _edit(BuildContext context, Package p) async {
    final kg = TextEditingController(text: kgStr(p.kg));
    final place = TextEditingController(text: p.place);
    final price = TextEditingController(text: '${p.price}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('№${p.listNo} · ${p.ownerCode}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: kg,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('weigh_kg'))),
          const SizedBox(height: 10),
          TextField(
              controller: place,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: tr('w_place'))),
          const SizedBox(height: 10),
          TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: tr('weigh_price'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('save'))),
        ],
      ),
    );
    if (ok != true) return;
    final k = double.tryParse(kg.text.replaceAll(',', '.'));
    final pr = int.tryParse(price.text.replaceAll(' ', ''));
    if (k == null || k <= 0 || pr == null || pr <= 0) return;
    await Repo.i.updatePackage(p.id, kg: k, place: place.text, price: pr);
    if (context.mounted) showMsg(context, tr('saved'), color: Brand.green);
  }

  @override
  Widget build(BuildContext context) {
    final list = _sortPackages(packages, sort);
    final total = list.fold<int>(0, (a, b) => a + b.price);
    const head = TextStyle(fontSize: 11, color: Brand.textMuted);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(children: [
          SegmentedButton<_Sort>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: _Sort.az, label: Text(tr('sort_az'))),
              ButtonSegment(value: _Sort.number, label: Text(tr('sort_no'))),
            ],
            selected: {sort},
            onSelectionChanged: (s) => onSort(s.first),
          ),
          const Spacer(),
          OutlinedButton.icon(
            onPressed: list.isEmpty ? null : () => _copy(context, list),
            icon: const Icon(Icons.copy, size: 18),
            label: Text(tr('copy_list')),
          ),
          PopupMenuButton<int>(
            onSelected: (_) => _reset(context),
            itemBuilder: (_) => [PopupMenuItem(value: 1, child: Text(tr('list_reset')))],
          ),
        ]),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(children: [
          const SizedBox(width: 40, child: Text('№', style: head)),
          Expanded(child: Text(tr('client_code'), style: head)),
          SizedBox(width: 56, child: Text(tr('w_place'), style: head)),
          SizedBox(width: 84, child: Text(tr('weigh_price'), style: head, textAlign: TextAlign.right)),
        ]),
      ),
      Expanded(
        child: list.isEmpty
            ? EmptyView(tr('pickup_none'), icon: Icons.inventory_2_outlined)
            : ListView.separated(
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1, color: Brand.line),
                itemBuilder: (context, i) {
                  final p = list[i];
                  return InkWell(
                    onTap: () => _edit(context, p),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(children: [
                        SizedBox(
                            width: 40,
                            child: Text('${p.listNo}', style: const TextStyle(color: Brand.textMuted))),
                        Expanded(
                          child: Text(p.ownerCode,
                              style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                        ),
                        SizedBox(width: 56, child: Text(p.place.isEmpty ? '${p.pieces}' : p.place)),
                        SizedBox(
                          width: 84,
                          child: p.isPaid
                              ? Text(tr('paid'),
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700, fontSize: 12))
                              : Text('${money(p.price)} ₸', textAlign: TextAlign.right),
                        ),
                      ]),
                    ),
                  );
                },
              ),
      ),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Brand.line))),
        child: Text(tr('list_total', {'n': list.length, 'sum': money(total)}),
            textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    ]);
  }
}
