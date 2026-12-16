import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../ad_banner.dart';
import '../widgets.dart';
import 'admin_pages.dart';
import 'cash_page.dart';
import 'paid_page.dart';
import 'scan_page.dart';
import 'warehouse_pages.dart';
import 'weigh_page.dart';

class _Item {
  final String key;
  final IconData icon;
  final bool adminOnly;
  final Widget Function(AppUser me, AppSettings s) build;
  const _Item(this.key, this.icon, this.build, {this.adminOnly = false});
}

final _items = <_Item>[
  _Item('s_scan', Icons.qr_code_scanner, (me, s) => const ScanPage()),
  _Item('s_weigh', Icons.scale, (me, s) => WeighPage(settings: s)),
  _Item('s_pickup', Icons.handshake_outlined, (me, s) => PickupPage(settings: s)),
  _Item('s_unclaimed', Icons.help_outline, (me, s) => const UnclaimedPage()),
  _Item('s_upload', Icons.upload_file, (me, s) => const UploadPage(), adminOnly: true),
  _Item('s_batches', Icons.view_list, (me, s) => const BatchesPage(), adminOnly: true),
  _Item('s_overdue', Icons.timer_off_outlined, (me, s) => OverduePage(settings: s), adminOnly: true),
  _Item('s_paid', Icons.payments_outlined, (me, s) => const PaidPage(), adminOnly: true),
  _Item('s_cash', Icons.point_of_sale, (me, s) => const CashPage(), adminOnly: true),
  _Item('s_clients', Icons.people_outline, (me, s) => ClientsPage(me: me), adminOnly: true),
  _Item('s_stats', Icons.bar_chart, (me, s) => StatsPage(settings: s), adminOnly: true),
  _Item('s_ads', Icons.campaign_outlined, (me, s) => const AdsPage(), adminOnly: true),
  _Item('s_settings', Icons.settings_outlined, (me, s) => SettingsPage(settings: s), adminOnly: true),
];

class StaffHome extends StatefulWidget {
  final AppUser me;
  final VoidCallback onClientView;
  const StaffHome({super.key, required this.me, required this.onClientView});

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  int _sel = 0;
  late final Stream<AppSettings> _settings = Repo.i.watchSettings();

  @override
  Widget build(BuildContext context) {
    final items = _items.where((i) => !i.adminOnly || widget.me.isAdmin).toList();
    if (_sel >= items.length) _sel = 0;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return StreamBuilder<AppSettings>(
      stream: _settings,
      builder: (context, snap) {
        final s = snap.data ?? const AppSettings();
        final page = items[_sel].build(widget.me, s);
        final actions = [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: LangPicker()),
          IconButton(
            tooltip: tr('client_app'),
            onPressed: widget.onClientView,
            icon: const Icon(Icons.phone_android),
          ),
          IconButton(
            tooltip: tr('logout'),
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ];
        final title = Text('${tr(items[_sel].key)} · ${widget.me.name}');
        if (wide) {
          return Scaffold(
            appBar: AppBar(title: title, actions: actions),
            body: Row(children: [
              NavigationRail(
                scrollable: true,
                selectedIndex: _sel,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => _sel = i),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Image.asset('assets/icon.png', width: 48),
                ),
                destinations: [
                  for (final i in items) NavigationRailDestination(icon: Icon(i.icon), label: Text(tr(i.key))),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: page),
            ]),
          );
        }
        return Scaffold(
          appBar: AppBar(title: title, actions: actions.sublist(1)),
          drawer: Drawer(
            child: ListView(children: [
              DrawerHeader(child: Image.asset('assets/logo.png')),
              for (var n = 0; n < items.length; n++)
                ListTile(
                  leading: Icon(items[n].icon),
                  title: Text(tr(items[n].key)),
                  selected: n == _sel,
                  onTap: () {
                    setState(() => _sel = n);
                    Navigator.pop(context);
                  },
                ),
              const Padding(padding: EdgeInsets.all(16), child: LangPicker()),
            ]),
          ),
          body: page,
        );
      },
    );
  }
}
