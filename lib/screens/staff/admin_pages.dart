import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cash.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/parse.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';

// ------------------------------------------------------------------ upload

class UploadPage extends StatefulWidget {
  const UploadPage({super.key});
  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  ParsedBatch? _parsed;
  final _code = TextEditingController();
  final _kg = TextEditingController();
  TrackStatus _status = TrackStatus.china;
  bool _busy = false;
  String _progress = '';

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['txt', 'csv', 'xlsx']);
    if (f == null) return;
    try {
      final bytes = await f.readAsBytes();
      final p = parseLines(fileToLines(bytes, f.name), fileName: f.name);
      setState(() {
        _parsed = p;
        _code.text = p.code;
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    }
  }

  Future<void> _upload() async {
    final p = _parsed!;
    p.code = _code.text.trim().toUpperCase();
    if (p.code.isEmpty) return;
    setState(() => _busy = true);
    try {
      final n = await Repo.i.uploadBatch(
        p,
        status: _status,
        chinaKg: double.tryParse(_kg.text.replaceAll(',', '.')) ?? 0,
        onProgress: (d, t) => setState(() => _progress = tr('upload_progress', {'n': d, 't': t})),
      );
      if (!mounted) return;
      showMsg(context, tr('upload_done', {'n': n}), color: Brand.green);
      setState(() {
        _parsed = null;
        _kg.clear();
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _parsed;
    return PageBody(
      maxWidth: 700,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 64)),
          onPressed: _busy ? null : _pick,
          icon: const Icon(Icons.upload_file),
          label: Text(tr('upload_pick'), style: const TextStyle(fontSize: 16)),
        ),
        if (p != null) ...[
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('upload_summary', {'u': p.uniqueCount, 't': p.totalLines, 'r': p.repeatedCount}),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (p.invalid.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(tr('upload_invalid', {'n': p.invalid.length}), style: const TextStyle(color: Brand.red)),
                  Text(p.invalid.take(20).join(', '), style: const TextStyle(fontFamily: 'monospace')),
                ],
                const SizedBox(height: 16),
                TextField(controller: _code, decoration: InputDecoration(labelText: tr('upload_code'))),
                const SizedBox(height: 12),
                Text(tr('upload_status')),
                const SizedBox(height: 6),
                SegmentedButton<TrackStatus>(
                  segments: [
                    ButtonSegment(value: TrackStatus.china, label: Text(statusText(TrackStatus.china))),
                    ButtonSegment(value: TrackStatus.almaty, label: Text(statusText(TrackStatus.almaty))),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) => setState(() => _status = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _kg,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('upload_china_kg')),
                ),
                const SizedBox(height: 16),
                if (_busy) ...[const LinearProgressIndicator(), const SizedBox(height: 6), Text(_progress)],
                FilledButton.icon(
                  onPressed: _busy ? null : _upload,
                  icon: const Icon(Icons.cloud_upload),
                  label: Text(tr('upload_go')),
                ),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------------ batches

class BatchesPage extends StatefulWidget {
  const BatchesPage({super.key});
  @override
  State<BatchesPage> createState() => _BatchesPageState();
}

class _BatchesPageState extends State<BatchesPage> {
  late final Stream<List<Batch>> _batches = Repo.i.watchBatches();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Batch>>(
      stream: _batches,
      builder: (context, snap) {
        if (snap.hasError) return EmptyView('${snap.error}');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        if (snap.data!.isEmpty) return EmptyView(tr('not_found'));
        return PageBody(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            for (final b in snap.data!)
              Card(
                child: ListTile(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BatchDetails(batch: b))),
                  leading: Icon(statusIcon(parseStatus(b.status)), color: statusColor(parseStatus(b.status))),
                  title: Text(b.code, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      '${tr('batch_tracks', {'n': b.count, 'p': b.pieces, 'kg': kgStr(b.chinaKg)})}\n${dateStr(b.createdAt)}'),
                  isThreeLine: true,
                  trailing: parseStatus(b.status) == TrackStatus.china
                      ? FilledButton.tonal(
                          onPressed: () async {
                            if (await confirm(context, tr('batch_almaty_q', {'c': b.code}))) {
                              final n = await Repo.i.markBatchAlmaty(b.code);
                              if (context.mounted) showMsg(context, tr('upload_done', {'n': n}), color: Brand.green);
                            }
                          },
                          child: Text(tr('batch_almaty')),
                        )
                      : StatusChip(parseStatus(b.status)),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class BatchDetails extends StatelessWidget {
  final Batch batch;
  const BatchDetails({super.key, required this.batch});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(batch.code)),
      body: FutureBuilder<List<Track>>(
        future: Repo.i.tracksOfBatch(batch.code),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!..sort((a, b) => a.status.index.compareTo(b.status.index));
          final counts = <TrackStatus, int>{};
          for (final t in list) {
            counts[t.status] = (counts[t.status] ?? 0) + 1;
          }
          final noOwner = list.where((t) => t.owner == null).length;
          return PageBody(
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in counts.entries) Chip(label: Text('${statusText(e.key)}: ${e.value}')),
                Chip(label: Text('${tr('s_unclaimed')}: $noOwner')),
              ]),
              const SizedBox(height: 12),
              for (final t in list)
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text(t.code, style: const TextStyle(fontFamily: 'monospace')),
                    subtitle: Text(t.owner == null ? '—' : '${t.ownerCode} · ${t.ownerName}'),
                    trailing: StatusChip(t.status),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ overdue

class OverduePage extends StatefulWidget {
  final AppSettings settings;
  const OverduePage({super.key, required this.settings});
  @override
  State<OverduePage> createState() => _OverduePageState();
}

class _OverduePageState extends State<OverduePage> {
  late final Stream<List<Package>> _ready = Repo.i.watchReady();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Package>>(
      stream: _ready,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final now = DateTime.now();
        final list = snap.data!.where((p) => p.isOverdue(now, widget.settings.holdDays)).toList()
          ..sort((a, b) => b.daysWaiting(now).compareTo(a.daysWaiting(now)));
        if (list.isEmpty) return EmptyView(tr('overdue_empty'), icon: Icons.thumb_up_alt_outlined);
        return PageBody(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            for (final p in list)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Brand.red,
                    child: Text('${p.daysWaiting(now)}', style: const TextStyle(color: Colors.white)),
                  ),
                  title: Text('${p.ownerCode} · ${p.ownerName}'),
                  subtitle: Text('${kgStr(p.kg)} кг · ${money(p.price)} ₸ · ${dateStr(p.readyAt)}\n'
                      '${p.tracks.join(', ')}'),
                  isThreeLine: true,
                  trailing: OutlinedButton(
                    onPressed: () async {
                      if (await confirm(context, tr('overdue_sell_q', {'c': p.ownerCode}))) {
                        await Repo.i.sellPackage(p);
                      }
                    },
                    child: Text(tr('overdue_sell')),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ clients

class ClientsPage extends StatefulWidget {
  final AppUser me;
  const ClientsPage({super.key, required this.me});
  @override
  State<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<ClientsPage> {
  final _ctrl = TextEditingController();
  String _q = '';
  final List<AppUser> _page = [];
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _hasMore = true;
  bool _loading = false;
  List<AppUser>? _results; // null = not searching
  int? _total;

  @override
  void initState() {
    super.initState();
    _loadMore();
    Repo.i.countClients().then((n) {
      if (mounted) setState(() => _total = n);
    });
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      final (list, cursor) = await Repo.i.clientsPage(after: _cursor);
      setState(() {
        _page.addAll(list);
        _cursor = cursor;
        _hasMore = cursor != null;
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    setState(() => _q = q);
    if (q.isEmpty) {
      setState(() => _results = null);
      return;
    }
    if (isValidTrack(normalizeTrack(q)) && RegExp(r'[A-Za-z]').hasMatch(q) && !q.toUpperCase().startsWith('AB')) {
      await _searchTrack();
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await Repo.i.searchClients(q);
      if (r.isEmpty && isValidTrack(normalizeTrack(q))) {
        await _searchTrack();
      }
      setState(() => _results = r);
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _searchTrack() async {
    final t = await Repo.i.findTrack(_q);
    if (!mounted) return;
    if (t == null) {
      showMsg(context, tr('not_found'));
      return;
    }
    showModalBottomSheet(
      context: context,
      builder: (_) => ListTile(
        contentPadding: const EdgeInsets.all(20),
        title: Text(t.code, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold)),
        subtitle: Text('${t.owner == null ? '—' : '${t.ownerCode} · ${t.ownerName}'}\n${t.batch ?? ''}'),
        trailing: StatusChip(t.status),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _results != null;
    final list = _results ?? _page;
    return PageBody(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _ctrl,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: '${tr('search')}: ABU4433 / имя / телефон / трек-код',
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              if (searching)
                IconButton(
                  tooltip: tr('cancel'),
                  onPressed: () {
                    _ctrl.clear();
                    setState(() {
                      _q = '';
                      _results = null;
                    });
                  },
                  icon: const Icon(Icons.close),
                ),
              IconButton(tooltip: tr('search'), onPressed: _search, icon: const Icon(Icons.arrow_forward)),
            ]),
          ),
          onSubmitted: (_) => _search(),
        ),
        const SizedBox(height: 8),
        Text(searching
            ? '${tr('search')} «$_q»: ${list.length}'
            : '${tr('stats_clients')}: ${_total ?? '…'}'),
        const SizedBox(height: 8),
        if (searching && list.isEmpty && !_loading) EmptyView(tr('client_not_found'), icon: Icons.person_search),
        for (final u in list)
          Card(
            child: ListTile(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => ClientDetails(client: u, me: widget.me))),
              leading: CircleAvatar(child: Text(u.name.trim().isEmpty ? '?' : u.name.trim()[0].toUpperCase())),
              title: Text('${u.code} · ${u.name}'),
              subtitle: Text('${u.phone} · ${u.email}'),
              trailing: u.role == Role.client ? null : Chip(label: Text(tr('role_${u.role.name}'))),
            ),
          ),
        if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
        if (!searching && _hasMore && !_loading)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: OutlinedButton(onPressed: _loadMore, child: Text(tr('show_more'))),
          ),
      ]),
    );
  }
}

class ClientDetails extends StatefulWidget {
  final AppUser client;
  final AppUser me;
  const ClientDetails({super.key, required this.client, required this.me});
  @override
  State<ClientDetails> createState() => _ClientDetailsState();
}

class _ClientDetailsState extends State<ClientDetails> {
  late Role _role = widget.client.role;
  late final Future<List<Track>> _tracks = Repo.i.tracksOfOwner(widget.client.uid);

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    return Scaffold(
      appBar: AppBar(title: Text('${c.code} · ${c.name}')),
      body: PageBody(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: ListTile(
              title: Text(c.phone),
              subtitle: Text(c.email),
              trailing: c.phone.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.chat, color: Brand.green), onPressed: () => openWhatsApp(c.phone)),
            ),
          ),
          if (c.uid != widget.me.uid)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Text('${tr('role')}:  '),
                  SegmentedButton<Role>(
                    segments: [for (final r in Role.values) ButtonSegment(value: r, label: Text(tr('role_${r.name}')))],
                    selected: {_role},
                    onSelectionChanged: (s) async {
                      await Repo.i.setRole(c.uid, s.first);
                      setState(() => _role = s.first);
                      if (context.mounted) showMsg(context, tr('saved'), color: Brand.green);
                    },
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FutureBuilder<List<Track>>(
            future: _tracks,
            builder: (context, snap) {
              if (!snap.hasData) return const LinearProgressIndicator();
              final list = snap.data!..sort((a, b) => a.status.index.compareTo(b.status.index));
              return Column(children: [
                for (final t in list)
                  Card(
                    child: ListTile(
                      dense: true,
                      title: Text(t.code, style: const TextStyle(fontFamily: 'monospace')),
                      subtitle: Text(t.batch ?? ''),
                      trailing: StatusChip(t.status),
                    ),
                  ),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ stats

class StatsPage extends StatefulWidget {
  final AppSettings settings;
  const StatsPage({super.key, required this.settings});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsData {
  final Map<TrackStatus, int> counts;
  final int clients;
  final List<Package> closed;
  final List<Package> ready;
  final List<Package> paid;
  _StatsData(this.counts, this.clients, this.closed, this.ready, this.paid);
}

class _StatsPageState extends State<StatsPage> {
  late Future<_StatsData> _f = _load();

  Future<_StatsData> _load() async {
    final statuses = [TrackStatus.china, TrackStatus.almaty, TrackStatus.accepted];
    final counts = <TrackStatus, int>{};
    for (final s in statuses) {
      counts[s] = await Repo.i.countTracks(s);
    }
    final clients = await Repo.i.countClients();
    final since = DateTime.now().subtract(const Duration(days: 7));
    final closed = await Repo.i.packagesClosedSince(since);
    final paid = await Repo.i.watchPaidSince(since).first;
    final ready = await Repo.i.watchReady().first;
    return _StatsData(counts, clients, closed, ready, paid);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_StatsData>(
      future: _f,
      builder: (context, snap) {
        if (snap.hasError) return EmptyView('${snap.error}');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final d = snap.data!;
        final issued = d.closed.where((p) => p.status == 'issued').toList();
        final kg = issued.fold<double>(0, (a, b) => a + b.kg);
        final revenue = CashReport.from(issued: d.closed, paid: d.paid).total;
        final overdue = d.ready.where((p) => p.isOverdue(DateTime.now(), widget.settings.holdDays)).length;
        return PageBody(
          child: RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Row(children: [
                Expanded(child: Text(tr('stats_week'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                IconButton(onPressed: () => setState(() => _f = _load()), icon: const Icon(Icons.refresh)),
              ]),
              _Tiles([
                (tr('stats_kg'), kgStr(kg)),
                (tr('stats_revenue'), money(revenue)),
                (tr('stats_issued'), '${issued.length}'),
              ]),
              const SizedBox(height: 20),
              Text(tr('stats_now'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              _Tiles([
                (tr('stats_china'), '${d.counts[TrackStatus.china]}'),
                (tr('stats_almaty'), '${d.counts[TrackStatus.almaty]}'),
                (tr('stats_accepted'), '${d.counts[TrackStatus.accepted]}'),
                (tr('stats_ready'), '${d.ready.length}'),
                (tr('stats_overdue'), '$overdue'),
                (tr('stats_clients'), '${d.clients}'),
              ]),
            ]),
          ),
        );
      },
    );
  }
}

class _Tiles extends StatelessWidget {
  final List<(String, String)> items;
  const _Tiles(this.items);

  @override
  Widget build(BuildContext context) => Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (label, value) in items)
          SizedBox(
            width: 200,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 6),
                  Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Brand.blueDark)),
                ]),
              ),
            ),
          ),
      ]);
}

// ------------------------------------------------------------------ settings

class SettingsPage extends StatefulWidget {
  final AppSettings settings;
  const SettingsPage({super.key, required this.settings});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _price = TextEditingController(text: '${widget.settings.pricePerKg}');
  late final _wa = TextEditingController(text: widget.settings.whatsapp);
  late final _hold = TextEditingController(text: '${widget.settings.holdDays}');

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 500,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('set_price'))),
        const SizedBox(height: 12),
        TextField(
            controller: _wa, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('set_whatsapp'))),
        const SizedBox(height: 12),
        TextField(
            controller: _hold,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('set_hold'))),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () async {
            await Repo.i.saveSettings(AppSettings(
              pricePerKg: int.tryParse(_price.text) ?? 1700,
              whatsapp: _wa.text.trim(),
              holdDays: int.tryParse(_hold.text) ?? 4,
            ));
            if (context.mounted) showMsg(context, tr('saved'), color: Brand.green);
          },
          child: Text(tr('save')),
        ),
      ]),
    );
  }
}
