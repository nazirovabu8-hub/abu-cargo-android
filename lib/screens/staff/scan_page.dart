import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';
import 'camera_scanner.dart';

/// Warehouse acceptance. A USB barcode scanner works like a keyboard: it types
/// the code and presses Enter, so the input field must always keep focus.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _history = <ScanResult>[];
  final _undone = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit(String v) async {
    _ctrl.clear();
    _focus.requestFocus();
    if (v.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await Repo.i.scan(v);
      setState(() {
        _history.insert(0, r);
        _undone.remove(r.code);
      });
    } catch (e) {
      if (mounted) showMsg(context, '${tr('error')}: $e', color: Brand.red);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focus.requestFocus();
    }
  }

  /// Phone camera: keeps scanning parcel after parcel, each one accepted at once.
  Future<void> _cameraScan() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScannerPage(
          title: tr('s_scan'),
          onCode: (code) async {
            final r = await Repo.i.scan(code);
            if (mounted) {
              setState(() {
                _history.insert(0, r);
                _undone.remove(r.code);
              });
            }
            final (color, _, text) = _look(r);
            final t = r.track;
            final who = t?.owner != null ? '\n${t!.ownerCode} · ${t.ownerName}' : '';
            return (text: '$text$who\n${r.code}', color: color);
          },
        ),
      ),
    );
  }

  Future<void> _undo(ScanResult r) async {
    await Repo.i.undoScan(r.code);
    setState(() => _undone.add(r.code));
    if (mounted) showMsg(context, tr('scan_undone'));
    _focus.requestFocus();
  }

  (Color, IconData, String) _look(ScanResult r) {
    final owner = r.track?.owner;
    switch (r.kind) {
      case ScanKind.accepted:
        return owner == null
            ? (Brand.orange, Icons.help_outline, '${tr('scan_ok')} · ${tr('scan_no_owner')}')
            : (Brand.green, Icons.check_circle, tr('scan_ok'));
      case ScanKind.acceptedNoBatch:
        return (Colors.amber.shade800, Icons.new_releases_outlined,
            owner == null ? '${tr('scan_unknown')} · ${tr('scan_no_owner')}' : tr('scan_unknown'));
      case ScanKind.duplicate:
        return (Brand.orange, Icons.repeat, tr('scan_dup'));
      case ScanKind.late:
        return (Colors.blueGrey, Icons.info_outline, tr('scan_status_late', {'s': statusText(r.track!.status)}));
      case ScanKind.invalid:
        return (Brand.red, Icons.error_outline, tr('track_invalid'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _history.isEmpty ? null : _history.first;
    final accepted = _history.where((r) =>
        (r.kind == ScanKind.accepted || r.kind == ScanKind.acceptedNoBatch) && !_undone.contains(r.code));
    return PageBody(
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (!kIsWeb) ...[
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
            onPressed: _cameraScan,
            icon: const Icon(Icons.photo_camera),
            label: Text(tr('cam_scan'), style: const TextStyle(fontSize: 17)),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          autofocus: kIsWeb,
          style: const TextStyle(fontSize: 22, fontFamily: 'monospace'),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.qr_code_scanner),
            hintText: tr('scan_hint'),
            suffixIcon: _busy ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()) : null,
          ),
          onSubmitted: _submit,
        ),
        const SizedBox(height: 16),
        if (last != null) _bigResult(last),
        const SizedBox(height: 16),
        Text(tr('scan_session', {'n': accepted.length}), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final r in _history.skip(1)) _row(r),
      ]),
    );
  }

  Widget _bigResult(ScanResult r) {
    final (color, icon, text) = _look(r);
    final t = r.track;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(icon, color: Colors.white, size: 56),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(r.code, style: const TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'monospace')),
            if (t?.owner != null)
              Text('${t!.ownerCode} · ${t.ownerName}',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
            if ((t?.pieces ?? 1) > 1)
              Text(tr('pieces', {'n': t!.pieces}), style: const TextStyle(color: Colors.white, fontSize: 18)),
          ]),
        ),
        if (_canUndo(r))
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
            onPressed: () => _undo(r),
            child: Text(tr('scan_undo')),
          ),
      ]),
    );
  }

  bool _canUndo(ScanResult r) =>
      (r.kind == ScanKind.accepted || r.kind == ScanKind.acceptedNoBatch) && !_undone.contains(r.code);

  Widget _row(ScanResult r) {
    final (color, icon, text) = _look(r);
    final t = r.track;
    final undone = _undone.contains(r.code);
    return Card(
      child: ListTile(
        dense: true,
        leading: Icon(undone ? Icons.undo : icon, color: undone ? Colors.grey : color),
        title: Text(r.code,
            style: TextStyle(fontFamily: 'monospace', decoration: undone ? TextDecoration.lineThrough : null)),
        subtitle: Text([text, if (t?.owner != null) '${t!.ownerCode} ${t.ownerName}'].join(' · ')),
        trailing: _canUndo(r) ? TextButton(onPressed: () => _undo(r), child: Text(tr('scan_undo'))) : null,
      ),
    );
  }
}

/// Helper used by several pages: ask for a client code and resolve it.
Future<AppUser?> askClient(BuildContext context) async {
  final ctrl = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('client_code')),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'ABU4433'),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(tr('ok'))),
      ],
    ),
  );
  if (code == null || code.trim().isEmpty) return null;
  final u = await Repo.i.findClientByCode(code);
  if (u == null && context.mounted) showMsg(context, tr('client_not_found'), color: Brand.red);
  return u;
}
