// Client track list card + detail page, following the "Абу.Карго отслеживание"
// design (Main.dc.html / Detail.dc.html, 2026-11-19).
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/repo.dart';
import '../../core/theme.dart';
import '../widgets.dart';

/// One of the three visible stages: China warehouse → Almaty → Abu Cargo pickup.
enum StepState { pending, current, done, failed }

/// Maps the 7 internal statuses onto the 3 stages shown to clients.
List<StepState> stagesOf(TrackStatus s) => switch (s) {
      TrackStatus.registered => [StepState.pending, StepState.pending, StepState.pending],
      TrackStatus.china => [StepState.current, StepState.pending, StepState.pending],
      TrackStatus.almaty => [StepState.done, StepState.current, StepState.pending],
      TrackStatus.accepted => [StepState.done, StepState.done, StepState.current],
      TrackStatus.ready || TrackStatus.issued => [StepState.done, StepState.done, StepState.done],
      TrackStatus.sold => [StepState.done, StepState.done, StepState.failed],
    };

/// Text and background colors of the status pill.
(Color, Color) pillColors(TrackStatus s) => switch (s) {
      TrackStatus.registered => (Brand.textSoft, Brand.tile),
      TrackStatus.china => (Brand.chinaText, Brand.chinaBg),
      TrackStatus.almaty || TrackStatus.accepted => (Brand.orangeText, Brand.orangeBg),
      TrackStatus.ready => (Colors.white, Brand.green),
      TrackStatus.issued => (Brand.textSoft, Brand.tile),
      TrackStatus.sold => (Colors.white, Brand.red),
    };

const _months = {
  'ru': ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'],
  'uz': ['янв', 'фев', 'мар', 'апр', 'май', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек'],
  'kk': ['қаң', 'ақп', 'нау', 'сәу', 'мам', 'мау', 'шіл', 'там', 'қыр', 'қаз', 'қар', 'жел'],
};

String shortDate(DateTime? d) {
  if (d == null) return '';
  final m = _months[Lang.instance.value] ?? _months['ru']!;
  return '${d.day} ${m[d.month - 1]}';
}

/// "JT5546927168258" → "JT 5546 9271 6825 8" for easier reading.
String prettyCode(String c) {
  final m = RegExp(r'^([A-Z]+)(.*)$').firstMatch(c);
  final prefix = m?.group(1) ?? '';
  final rest = m?.group(2) ?? c;
  final groups = [for (var i = 0; i < rest.length; i += 4) rest.substring(i, i + 4 > rest.length ? rest.length : i + 4)];
  return [if (prefix.isNotEmpty) prefix, ...groups].join(' ');
}

class StatusPill extends StatelessWidget {
  final TrackStatus status;
  const StatusPill(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = pillColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(tr('pill_${status.name}'),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg), overflow: TextOverflow.ellipsis),
    );
  }
}

/// ● — ● — ○ progress line from the list card.
class StageDots extends StatelessWidget {
  final TrackStatus status;
  const StageDots(this.status, {super.key});

  Color _dot(StepState s) => switch (s) {
        StepState.done => Brand.green,
        StepState.current => Brand.orange,
        StepState.failed => Brand.red,
        StepState.pending => Brand.line,
      };

  @override
  Widget build(BuildContext context) {
    final st = stagesOf(status);
    Widget dot(StepState s) => Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: _dot(s), shape: BoxShape.circle),
        );
    Widget line(StepState next) => Expanded(
          child: Container(
            height: 3,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: next == StepState.pending ? Brand.line : (next == StepState.failed ? Brand.red : Brand.green),
          ),
        );
    return Row(children: [dot(st[0]), line(st[1]), dot(st[1]), line(st[2]), dot(st[2])]);
  }
}

/// "№70 · 3 шт · Место: 9Ш" — what the client needs at the pickup counter.
String pickupInfo(Package p) => [
      if (p.listNo > 0) '№${p.listNo}',
      tr('pcs', {'n': p.pieces}),
      if (p.place.isNotEmpty) '${tr('w_place')}: ${p.place}',
      if (p.isPaid) tr('paid'),
    ].join(' · ');

class TrackCard extends StatelessWidget {
  final Track t;
  final Package? pkg;
  const TrackCard({super.key, required this.t, this.pkg});

  @override
  Widget build(BuildContext context) {
    final ready = t.status == TrackStatus.ready;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: ready ? Border.all(color: Brand.green, width: 2) : null,
        boxShadow: const [BoxShadow(color: Color(0x14141E32), blurRadius: 3, offset: Offset(0, 1))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TrackDetailPage(t: t))),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(color: Brand.tile, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.photo_camera_outlined, color: Brand.textMuted, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      // Never cut the track code: shrink it a little on narrow phones instead.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(prettyCode(t.code),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Brand.text)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusPill(t.status),
                  ]),
                  const SizedBox(height: 8),
                  StageDots(t.status),
                  const SizedBox(height: 6),
                  Text(
                    ready ? tr('waiting_pickup') : tr('route'),
                    style: const TextStyle(fontSize: 12, color: Brand.textMuted),
                  ),
                  if (ready && pkg != null) ...[
                    const SizedBox(height: 4),
                    Text(pickupInfo(pkg!),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.green)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ detail page

class TrackDetailPage extends StatelessWidget {
  final Track t;
  const TrackDetailPage({super.key, required this.t});

  (Color, Color) _bannerColors(TrackStatus s) => switch (s) {
        TrackStatus.ready => (Colors.white, Brand.green),
        TrackStatus.china => (Brand.chinaText, Brand.chinaBg),
        TrackStatus.almaty || TrackStatus.accepted => (const Color(0xFF6E3305), Brand.orangeBg),
        TrackStatus.sold => (Colors.white, Brand.red),
        _ => (Brand.text, Brand.tile),
      };

  @override
  Widget build(BuildContext context) {
    final pkgStream = t.packageId == null ? null : Repo.i.watchPackage(t.packageId!);
    return StreamBuilder<Package?>(
      stream: pkgStream,
      builder: (context, snap) {
        final p = snap.data;
        final (fg, bg) = _bannerColors(t.status);
        final st = stagesOf(t.status);
        final sub = [
          tr('pieces', {'n': t.pieces}),
          if (p != null) '${kgStr(p.kg)} кг',
        ].join(' · ');
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 72,
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(prettyCode(t.code), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              Text(sub, style: const TextStyle(fontSize: 13, color: Brand.headerSub)),
            ]),
            actions: [
              // A track can be removed only while nothing has happened to it yet.
              if (t.status == TrackStatus.registered)
                IconButton(
                  tooltip: tr('delete'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    if (await confirm(context, tr('delete_track_q', {'code': t.code}))) {
                      await Repo.i.deleteMyTrack(t.code);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
            ],
          ),
          body: PageBody(
            maxWidth: 640,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              // current status banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('now_status'), style: TextStyle(fontSize: 13, color: fg)),
                  const SizedBox(height: 4),
                  Text(statusText(t.status), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: fg)),
                  const SizedBox(height: 4),
                  Text(tr('hint_${t.status.name}'), style: TextStyle(fontSize: 13, color: fg)),
                ]),
              ),
              const SizedBox(height: 20),
              _Step(
                n: 1,
                title: tr('stage_china'),
                state: st[0],
                date: shortDate(t.chinaAt),
                desc: st[0] == StepState.pending ? tr('step_wait') : tr('step_china_done'),
                last: false,
              ),
              _Step(
                n: 2,
                title: tr('stage_almaty'),
                state: st[1],
                date: shortDate(t.almatyAt),
                desc: st[1] == StepState.pending ? tr('step_wait') : tr('step_almaty_done'),
                last: false,
              ),
              _Step(
                n: 3,
                title: tr('stage_pickup'),
                state: st[2],
                date: st[2] == StepState.pending
                    ? tr('soon')
                    : shortDate(t.issuedAt ?? t.readyAt ?? t.acceptedAt),
                desc: st[2] == StepState.pending ? tr('step_pickup_wait') : statusText(t.status),
                last: true,
              ),
              const SizedBox(height: 4),
              // payment summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [BoxShadow(color: Color(0x14141E32), blurRadius: 3, offset: Offset(0, 1))],
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.status == TrackStatus.issued || (p?.isPaid ?? false) ? tr('paid') : tr('pay_on_pickup'),
                          style: const TextStyle(fontSize: 13, color: Brand.textMuted)),
                      const SizedBox(height: 2),
                      p == null
                          ? Text(tr('price_after_weigh'),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Brand.textSoft))
                          : Text('${money(p.price)} ₸',
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Brand.text)),
                      if (p != null && t.status == TrackStatus.ready) ...[
                        const SizedBox(height: 6),
                        Text(pickupInfo(p),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Brand.green)),
                      ],
                    ]),
                  ),
                  if (p != null) Text('${kgStr(p.kg)} кг', style: const TextStyle(fontSize: 13, color: Brand.textMuted)),
                ]),
              ),
            ]),
          ),
        );
      },
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String title;
  final StepState state;
  final String date;
  final String desc;
  final bool last;
  const _Step({
    required this.n,
    required this.title,
    required this.state,
    required this.date,
    required this.desc,
    required this.last,
  });

  @override
  Widget build(BuildContext context) {
    final Widget circle = switch (state) {
      StepState.done => const _Circle(color: Brand.green, icon: Icons.check),
      StepState.current => const _Circle(color: Brand.orange, icon: Icons.home_outlined, halo: Brand.orangeHalo),
      StepState.failed => const _Circle(color: Brand.red, icon: Icons.close),
      StepState.pending => Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFC3CAD3), width: 3),
          ),
        ),
    };
    final titleColor = switch (state) {
      StepState.current => Brand.orangeText,
      StepState.pending => Brand.textSoft,
      _ => Brand.text,
    };
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 32,
          child: Column(children: [
            circle,
            if (!last)
              Expanded(
                child: Container(width: 3, color: state == StepState.done ? Brand.green : Brand.line),
              ),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 20 : 24, top: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(
                  child: Text('$n. $title',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: state == StepState.current ? FontWeight.w700 : FontWeight.w600,
                          color: titleColor)),
                ),
                Text(date, style: const TextStyle(fontSize: 13, color: Brand.textMuted)),
              ]),
              const SizedBox(height: 6),
              Text(desc, style: const TextStyle(fontSize: 14, color: Brand.textSoft)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Circle extends StatelessWidget {
  final Color color;
  final IconData icon;
  final Color? halo;
  const _Circle({required this.color, required this.icon, this.halo});

  @override
  Widget build(BuildContext context) => Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: halo == null ? null : [BoxShadow(color: halo!, spreadRadius: 6)],
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      );
}
