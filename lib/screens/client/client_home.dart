import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../ad_banner.dart';
import '../login.dart';
import '../widgets.dart';
import 'track_design.dart';

class ClientHome extends StatefulWidget {
  final AppUser me;
  final VoidCallback? onStaffView;
  const ClientHome({super.key, required this.me, this.onStaffView});

  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  int _tab = 0;
  late final Stream<AppSettings> _settings = Repo.i.watchSettings();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppSettings>(
      stream: _settings,
      builder: (context, snap) {
        final s = snap.data ?? const AppSettings();
        final pages = [
          TracksTab(me: widget.me, settings: s),
          QrTab(me: widget.me),
          CalcTab(settings: s),
          ProfileTab(me: widget.me, settings: s, onStaffView: widget.onStaffView),
        ];
        final titles = [tr('tab_tracks'), tr('tab_qr'), tr('tab_calc'), tr('tab_profile')];
        return Scaffold(
          // The tracks tab draws its own taller header from the design.
          appBar: _tab == 0 ? null : AppBar(
            title: Text(titles[_tab]),
            actions: [
              if (s.whatsapp.isNotEmpty)
                IconButton(
                  tooltip: tr('whatsapp'),
                  onPressed: () => openWhatsApp(s.whatsapp),
                  icon: const Icon(Icons.chat_outlined),
                ),
            ],
          ),
          body: _tab == 0 ? pages[0] : PageBody(maxWidth: 640, child: pages[_tab]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: tr('tab_tracks')),
              NavigationDestination(icon: const Icon(Icons.qr_code), label: tr('tab_qr')),
              NavigationDestination(icon: const Icon(Icons.calculate_outlined), label: tr('tab_calc')),
              NavigationDestination(icon: const Icon(Icons.person_outline), label: tr('tab_profile')),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------------ tracks

class TracksTab extends StatefulWidget {
  final AppUser me;
  final AppSettings settings;
  const TracksTab({super.key, required this.me, required this.settings});

  @override
  State<TracksTab> createState() => _TracksTabState();
}

class _TracksTabState extends State<TracksTab> {
  late final Stream<List<Track>> _tracks = Repo.i.watchMyTracks();
  late final Stream<List<Package>> _packages = Repo.i.watchMyPackages();

  Future<void> _add() async {
    final ctrl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('add_track')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(hintText: tr('track_hint')),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(tr('add_track'))),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    try {
      final r = await Repo.i.addTrack(code, widget.me);
      if (!mounted) return;
      switch (r) {
        case AddTrackResult.added:
        case AddTrackResult.claimed:
          showMsg(context, tr('track_added'), color: Brand.green);
        case AddTrackResult.alreadyMine:
          showMsg(context, tr('track_mine'));
        case AddTrackResult.ownedByOther:
          showMsg(context, tr('track_other'), color: Brand.red);
        case AddTrackResult.invalid:
          showMsg(context, tr('track_invalid'), color: Brand.red);
      }
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(tr('add_track')),
      ),
      body: StreamBuilder<List<Package>>(
        stream: _packages,
        builder: (context, ps) => StreamBuilder<List<Track>>(
        stream: _tracks,
        builder: (context, ts) {
          final pkgs = {for (final p in ps.data ?? const <Package>[]) p.id: p};
          // Exactly the Main.dc.html layout: header + plain list of cards.
          final list = ts.data ?? const <Track>[];
          final active = list.where((t) => t.status.index < TrackStatus.issued.index).toList();
          final done = list.where((t) => t.status.index >= TrackStatus.issued.index).toList();
          final Widget body;
          if (ts.hasError) {
            body = EmptyView('${tr('error')}: ${ts.error}');
          } else if (!ts.hasData) {
            body = const Center(child: CircularProgressIndicator());
          } else if (list.isEmpty) {
            body = EmptyView(tr('no_tracks'), icon: Icons.inventory_2_outlined);
          } else {
            body = ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
              for (final t in [...active, ...done]) TrackCard(t: t, pkg: pkgs[t.packageId]),
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              color: Brand.blue,
              padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('tab_tracks'),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: Colors.white)),
                const SizedBox(height: 4),
                Text(ts.hasData ? inTransitText(active.length) : '',
                    style: const TextStyle(fontSize: 14, color: Brand.headerSub)),
              ]),
            ),
            const PageBody(maxWidth: 640, child: AdPanel()),
            Expanded(child: PageBody(maxWidth: 640, child: body)),
          ]);
        },
        ),
      ),
    );
  }
}

class ReadyCard extends StatelessWidget {
  final Package p;
  final int holdDays;
  const ReadyCard({super.key, required this.p, required this.holdDays});

  @override
  Widget build(BuildContext context) {
    final left = holdDays - p.daysWaiting(DateTime.now());
    final overdue = left <= 0;
    return Card(
      color: overdue ? const Color(0xFFFFEBEE) : const Color(0xFFE8F5E9),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(overdue ? Icons.warning_amber : Icons.check_circle, color: overdue ? Brand.red : Brand.green),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('ready_title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 8),
          Text(tr('ready_line', {'kg': kgStr(p.kg), 'price': money(p.price)}),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(tr('tracks_n', {'n': p.tracks.length})),
          const SizedBox(height: 6),
          Text(overdue ? tr('overdue') : tr('days_left', {'n': left}),
              style: TextStyle(color: overdue ? Brand.red : Brand.orange, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ QR

class QrTab extends StatelessWidget {
  final AppUser me;
  const QrTab({super.key, required this.me});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(tr('qr_title'), style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 8),
          Text(me.code,
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: Brand.blueDark, letterSpacing: 2)),
          const SizedBox(height: 16),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: QrImageView(data: me.code, size: 240),
          ),
          const SizedBox(height: 16),
          Text(tr('qr_hint'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ calculator

class CalcTab extends StatefulWidget {
  final AppSettings settings;
  const CalcTab({super.key, required this.settings});
  @override
  State<CalcTab> createState() => _CalcTabState();
}

class _CalcTabState extends State<CalcTab> {
  final _kg = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final kg = double.tryParse(_kg.text.replaceAll(',', '.')) ?? 0;
    final price = kg * widget.settings.pricePerKg;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(tr('calc_rate', {'p': money(widget.settings.pricePerKg)}),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      const SizedBox(height: 16),
      TextField(
        controller: _kg,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: tr('calc_kg'), suffixText: 'кг'),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 24),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Text(tr('calc_result')),
            const SizedBox(height: 8),
            Text('${money(price)} ₸',
                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Brand.blueDark)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Text(tr('calc_note'), style: const TextStyle(color: Colors.black54)),
    ]);
  }
}

// ------------------------------------------------------------------ profile

class ProfileTab extends StatelessWidget {
  final AppUser me;
  final AppSettings settings;
  final VoidCallback? onStaffView;
  const ProfileTab({super.key, required this.me, required this.settings, this.onStaffView});

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(me.name),
          subtitle: Text('${me.phone}\n${me.email}'),
          isThreeLine: true,
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: Text(tr('client_code')),
          trailing: Text(me.code, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Icon(Icons.language),
            const SizedBox(width: 16),
            Expanded(child: Text(tr('language'))),
            LangPicker(onChanged: (l) => Repo.i.updateProfile({'lang': l})),
          ]),
        ),
      ),
      if (settings.whatsapp.isNotEmpty)
        Card(
          child: ListTile(
            leading: const Icon(Icons.chat, color: Brand.green),
            title: Text(tr('whatsapp')),
            onTap: () => openWhatsApp(settings.whatsapp),
          ),
        ),
      if (onStaffView != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined),
            title: Text(tr('staff_panel')),
            onTap: onStaffView,
          ),
        ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.logout, color: Brand.red),
          title: Text(tr('logout')),
          onTap: () => FirebaseAuth.instance.signOut(),
        ),
      ),
      if (!me.isStaff)
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Brand.red),
            icon: const Icon(Icons.delete_forever_outlined),
            label: Text(tr('del_account')),
            onPressed: () async {
              if (!await confirm(context, tr('del_q'))) return;
              String? password;
              if (Repo.i.isEmailAccount) {
                if (!context.mounted) return;
                password = await showDialog<String>(context: context, builder: (_) => const PasswordDialog());
                if (password == null || password.isEmpty) return;
              }
              try {
                await Repo.i.deleteMyAccount(me, web: kIsWeb, password: password);
              } on FirebaseAuthException catch (e) {
                if (context.mounted) showMsg(context, authErrorText(e), color: Brand.red);
              } catch (e) {
                if (context.mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
              }
            },
          ),
        ),
    ]);
  }
}
