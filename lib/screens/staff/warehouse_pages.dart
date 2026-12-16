import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/parse.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';
import 'camera_scanner.dart';
import 'scan_page.dart';

// ------------------------------------------------------------------ pickup

class PickupPage extends StatefulWidget {
  final AppSettings settings;
  const PickupPage({super.key, required this.settings});
  @override
  State<PickupPage> createState() => _PickupPageState();
}

class _PickupPageState extends State<PickupPage> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  AppUser? _client;
  List<Package> _pkgs = [];
  bool _busy = false;
  String _filter = '';

  Future<void> _find(String code) async {
    _ctrl.clear();
    if (code.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      var u = await Repo.i.findClientByCode(code);
      // Not a client code? Maybe a parcel barcode was scanned: open its owner.
      if (u == null && isValidTrack(normalizeTrack(code))) {
        final t = await Repo.i.findTrack(code);
        if (t?.owner != null) u = await Repo.i.getUser(t!.owner!);
      }
      if (u == null) {
        if (mounted) showMsg(context, tr('client_not_found'), color: Brand.red);
        setState(() => _client = null);
        return;
      }
      final p = await Repo.i.readyPackagesOf(u.uid);
      setState(() {
        _client = u;
        _pkgs = p;
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focus.requestFocus();
    }
  }

  Future<void> _issue() async {
    setState(() => _busy = true);
    try {
      await Repo.i.issuePackages(_pkgs);
      if (mounted) showMsg(context, '${tr('pickup_done')}: ${_client!.code}', color: Brand.green);
      setState(() {
        _client = null;
        _pkgs = [];
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focus.requestFocus();
    }
  }

  /// Remote payment: goods stay in the warehouse, the client gets a push.
  Future<void> _setPaid(bool paid) async {
    final c = _client!;
    final list = _pkgs.where((p) => p.isPaid != paid).toList();
    if (list.isEmpty) return;
    final sum = list.fold<int>(0, (a, b) => a + b.price);
    final q = paid ? tr('pay_q', {'sum': money(sum), 'c': c.code}) : tr('pay_undo_q', {'c': c.code});
    if (!await confirm(context, q) || !mounted) return;
    setState(() => _busy = true);
    try {
      await (paid ? Repo.i.markPaid(list) : Repo.i.unmarkPaid(list));
      final fresh = await Repo.i.readyPackagesOf(c.uid);
      if (!mounted) return;
      setState(() => _pkgs = fresh);
      showMsg(context, paid ? tr('pay_done', {'c': c.code}) : tr('saved'), color: Brand.green);
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final kg = _pkgs.fold<double>(0, (a, b) => a + b.kg);
    final due = _pkgs.where((p) => !p.isPaid).fold<int>(0, (a, b) => a + b.price);
    final anyPaid = _pkgs.any((p) => p.isPaid);
    return PageBody(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (!kIsWeb) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
            onPressed: () async {
              final code = await CameraScannerPage.scanOnce(context, tr('s_pickup'));
              if (code != null) await _find(code);
            },
            icon: const Icon(Icons.photo_camera),
            label: Text(tr('cam_scan'), style: const TextStyle(fontSize: 17)),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          autofocus: kIsWeb,
          style: const TextStyle(fontSize: 22),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.qr_code), hintText: tr('pickup_hint')),
          onSubmitted: _find,
        ),
        const SizedBox(height: 16),
        if (_busy) const LinearProgressIndicator(),
        if (_client != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_client!.code} · ${_client!.name}',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                Text(_client!.phone),
                const Divider(height: 24),
                if (_pkgs.isEmpty)
                  Text(tr('pickup_none'), style: const TextStyle(color: Brand.red, fontSize: 18))
                else ...[
                  for (final p in _pkgs)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('№${p.listNo} · ${tr('w_place')}: ${p.place.isEmpty ? p.pieces : p.place} · ${kgStr(p.kg)} кг · ${money(p.price)} ₸', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(p.tracks.join(', '), style: const TextStyle(fontFamily: 'monospace')),
                      trailing: p.isPaid
                          ? Text(tr('paid'), style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700))
                          : Text(dateStr(p.readyAt)),
                    ),
                  const Divider(height: 24),
                  Text(due == 0 ? tr('paid_zero') : tr('pickup_total', {'kg': kgStr(kg), 'price': money(due)}),
                      style: TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w900, color: due == 0 ? Brand.green : Brand.blueDark)),
                  const SizedBox(height: 16),
                  if (due > 0) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                      onPressed: _busy ? null : () => _setPaid(true),
                      icon: const Icon(Icons.phone_android),
                      label: Text(tr('pay_remote'), style: const TextStyle(fontSize: 16)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Brand.green, minimumSize: const Size(0, 56)),
                    onPressed: _busy ? null : _issue,
                    icon: Icon(due == 0 ? Icons.check : Icons.payments_outlined),
                    label: Text(due == 0 ? tr('pickup_done') : tr('pickup_confirm'),
                        style: const TextStyle(fontSize: 18)),
                  ),
                  if (anyPaid)
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : () => _setPaid(false),
                        child: Text(tr('pay_undo')),
                      ),
                    ),
                ],
              ]),
            ),
          ),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(
            child: Text('${tr('stats_ready')}:', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          SizedBox(
            width: 220,
            child: TextField(
              decoration: InputDecoration(isDense: true, hintText: tr('search'), prefixIcon: const Icon(Icons.search)),
              onChanged: (v) => setState(() => _filter = v.trim().toUpperCase()),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        _ReadyList(filter: _filter, holdDays: widget.settings.holdDays, onTap: _find),
      ]),
    );
  }
}

/// Owns its own Firestore subscription: inside a ListView this widget may be
/// recreated when items above it change, and a fresh subscription always
/// delivers the current data (a reused stream would not replay it).
class _ReadyList extends StatefulWidget {
  final String filter;
  final int holdDays;
  final ValueChanged<String> onTap;
  const _ReadyList({required this.filter, required this.holdDays, required this.onTap});
  @override
  State<_ReadyList> createState() => _ReadyListState();
}

class _ReadyListState extends State<_ReadyList> {
  final Stream<List<Package>> _ready = Repo.i.watchReady();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Package>>(
      stream: _ready,
      builder: (context, snap) {
        if (snap.hasError) return Text('${tr('error')}: ${snap.error}', style: const TextStyle(color: Brand.red));
        final now = DateTime.now();
        final list = (snap.data ?? [])
            .where((p) => widget.filter.isEmpty || '${p.ownerCode} ${p.ownerName}'.toUpperCase().contains(widget.filter))
            .toList()
          ..sort((a, b) => a.ownerCode.compareTo(b.ownerCode));
        return Column(children: [
          for (final p in list)
            Card(
              child: ListTile(
                dense: true,
                onTap: () => widget.onTap(p.ownerCode),
                title: Text('${p.ownerCode} · ${p.ownerName}'),
                subtitle: Text('№${p.listNo} · ${tr('w_place')}: ${p.place.isEmpty ? p.pieces : p.place} · ${kgStr(p.kg)} кг · ${p.isPaid ? tr('paid') : '${money(p.price)} ₸'}'),
                trailing: Text(tr('days_n', {'n': p.daysWaiting(now)}),
                    style: TextStyle(color: p.isOverdue(now, widget.holdDays) ? Brand.red : null)),
              ),
            ),
        ]);
      },
    );
  }
}

// ------------------------------------------------------------------ unclaimed

class UnclaimedPage extends StatefulWidget {
  const UnclaimedPage({super.key});
  @override
  State<UnclaimedPage> createState() => _UnclaimedPageState();
}

class _UnclaimedPageState extends State<UnclaimedPage> {
  late final Stream<List<Track>> _accepted = Repo.i.watchAccepted();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Track>>(
      stream: _accepted,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!.where((t) => t.owner == null).toList()
          ..sort((a, b) => (b.acceptedAt ?? DateTime(0)).compareTo(a.acceptedAt ?? DateTime(0)));
        if (list.isEmpty) return EmptyView(tr('unclaimed_empty'), icon: Icons.verified_outlined);
        return PageBody(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            for (final t in list)
              Card(
                child: ListTile(
                  title: Text(t.code, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                  subtitle: Text([
                    if (t.batch != null) t.batch!,
                    if (t.notInBatch) tr('scan_unknown'),
                    if (t.pieces > 1) tr('pieces', {'n': t.pieces}),
                    dateStr(t.acceptedAt),
                  ].join(' · ')),
                  trailing: Wrap(spacing: 4, children: [
                    TextButton.icon(
                      onPressed: () async {
                        final u = await askClient(context);
                        if (u != null) await Repo.i.assignOwner(t.code, u);
                      },
                      icon: const Icon(Icons.person_add_alt),
                      label: Text(tr('unclaimed_assign')),
                    ),
                    IconButton(
                      tooltip: tr('scan_undo'),
                      onPressed: () async {
                        if (await confirm(context, '${tr('scan_undo')}: ${t.code}?')) {
                          await Repo.i.undoScan(t.code);
                        }
                      },
                      icon: const Icon(Icons.undo),
                    ),
                  ]),
                ),
              ),
          ]),
        );
      },
    );
  }
}
