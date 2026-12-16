import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/theme.dart';

void showMsg(BuildContext context, String text, {Color? color}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

Future<bool> confirm(BuildContext context, String text) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('no'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('yes'))),
      ],
    ),
  );
  return r == true;
}

Future<void> openWhatsApp(String number) async {
  final n = number.replaceAll(RegExp(r'[^0-9]'), '');
  if (n.isEmpty) return;
  await launchUrl(Uri.parse('https://wa.me/$n'), mode: LaunchMode.externalApplication);
}

class LangPicker extends StatelessWidget {
  final ValueChanged<String>? onChanged;
  const LangPicker({super.key, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: [for (final l in Lang.supported) ButtonSegment(value: l, label: Text(l.toUpperCase()))],
      selected: {Lang.instance.value},
      onSelectionChanged: (s) {
        Lang.instance.set(s.first);
        onChanged?.call(s.first);
      },
    );
  }
}

String statusText(TrackStatus s) => tr('st_${s.name}');

Color statusColor(TrackStatus s) => switch (s) {
      TrackStatus.registered => Colors.grey,
      TrackStatus.china => Colors.indigo,
      TrackStatus.almaty => Colors.teal,
      TrackStatus.accepted => Brand.blue,
      TrackStatus.ready => Brand.green,
      TrackStatus.issued => Colors.black45,
      TrackStatus.sold => Brand.red,
    };

IconData statusIcon(TrackStatus s) => switch (s) {
      TrackStatus.registered => Icons.hourglass_empty,
      TrackStatus.china => Icons.warehouse_outlined,
      TrackStatus.almaty => Icons.local_shipping_outlined,
      TrackStatus.accepted => Icons.scale_outlined,
      TrackStatus.ready => Icons.check_circle,
      TrackStatus.issued => Icons.done_all,
      TrackStatus.sold => Icons.block,
    };

class StatusChip extends StatelessWidget {
  final TrackStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(statusIcon(status), size: 14, color: c),
        const SizedBox(width: 4),
        Flexible(
          child: Text(statusText(status),
              style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
        ),
      ]),
    );
  }
}

/// Centered, width-limited page body for the web panel.
class PageBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageBody({super.key, required this.child, this.maxWidth = 900});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

class EmptyView extends StatelessWidget {
  final String text;
  final IconData icon;
  const EmptyView(this.text, {super.key, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Colors.black26),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          ]),
        ),
      );
}
