import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../core/i18n.dart';
import '../core/media/media_cache.dart';
import '../core/models.dart';
import '../core/repo.dart';
import 'widgets.dart';

/// Colors the admin can pick for an ad.
const adColors = <int>[
  0xFF1F6E9E, // brand blue
  0xFF0F3F63, // dark blue
  0xFF1E7B45, // green
  0xFFC2570C, // orange
  0xFFC62828, // red
  0xFF6A1B9A, // purple
  0xFF00838F, // teal
  0xFF37474F, // graphite
];

/// Size limits for ad files (they are downloaded by every client once).
const adImageMaxMb = 3;
const adVideoMaxMb = 20;

/// Height of the ad panel: taller when an ad has a picture or video.
double adHeight(Iterable<Ad> ads) => ads.any((a) => a.hasMedia) ? 190 : 132;

/// Opens an ad link: a web address, or a phone number → WhatsApp.
Future<void> openAdLink(String link) async {
  final l = link.trim();
  if (l.isEmpty) return;
  if (RegExp(r'^\+?[\d\s\-()]{6,}$').hasMatch(l)) return openWhatsApp(l);
  final uri = Uri.tryParse(l.contains('://') ? l : 'https://$l');
  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// The ad panel on the client's main screen.
///  - every time the client enters (app start, coming back to the app from
///    another app, or back to this tab) the next ad in turn is shown;
///  - while the client looks at the screen the ads change by themselves:
///    a text/picture ad after [interval], a video ad when the video ends;
///  - the client can also swipe between them.
class AdPanel extends StatefulWidget {
  /// Only for tests; the app reads the ads from Firestore.
  final Stream<List<Ad>>? ads;
  final Duration interval;
  const AdPanel({super.key, this.ads, this.interval = const Duration(seconds: 6)});
  @override
  State<AdPanel> createState() => _AdPanelState();
}

class _AdPanelState extends State<AdPanel> with WidgetsBindingObserver {
  static const _key = 'ad_turn';
  static const _videoFallback = Duration(seconds: 60); // if a video never reports its end
  StreamSubscription<List<Ad>>? _sub;
  List<Ad> _ads = const [];
  PageController? _page;
  Timer? _timer;
  int? _turn; // how many times the client has entered
  int _current = 0; // page shown now

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = (widget.ads ?? Repo.i.watchActiveAds()).listen((ads) {
      final reset = ads.length != _ads.length;
      setState(() => _ads = ads);
      if (widget.ads == null) cleanMediaCache(ads.map((a) => a.mediaPath).where((p) => p.isNotEmpty));
      if (reset) _newController();
    });
    _nextTurn();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _nextTurn(); // came back to the app → next ad
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  Future<void> _nextTurn() async {
    var t = (_turn ?? -1) + 1;
    try {
      final p = await SharedPreferences.getInstance();
      t = (p.getInt(_key) ?? -1) + 1;
      await p.setInt(_key, t);
    } catch (_) {}
    if (!mounted) return;
    _turn = t;
    _newController();
  }

  /// Puts the panel on the ad for the current turn. A big virtual page range
  /// lets the ads go round in both directions.
  void _newController() {
    if (_turn == null || _ads.isEmpty) return setState(() {});
    final old = _page;
    _current = _ads.length * 1000 + _turn! % _ads.length;
    setState(() => _page = PageController(initialPage: _current));
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    _schedule();
  }

  /// Plans the move to the next ad.
  void _schedule() {
    _timer?.cancel();
    if (_ads.length < 2) return;
    final ad = _ads[_current % _ads.length];
    _timer = Timer(ad.isVideo ? _videoFallback : widget.interval, _next);
  }

  void _next() {
    final c = _page;
    if (c == null || !c.hasClients || _ads.length < 2) return;
    c.nextPage(duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _timer?.cancel();
    _page?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    final page = _page;
    if (ads.isEmpty || page == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: SizedBox(
        height: adHeight(ads),
        child: Listener(
          // the client touched the ads → give them the full time again
          onPointerDown: (_) => _timer?.cancel(),
          onPointerUp: (_) => _schedule(),
          child: PageView.builder(
            key: ObjectKey(page),
            controller: page,
            onPageChanged: (i) {
              _current = i;
              _schedule();
            },
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AdCard(
                ad: ads[i % ads.length],
                index: i % ads.length,
                total: ads.length,
                // a video plays once, then the next ad comes; a single ad loops
                onVideoEnd: ads.length > 1 ? () { if (i == _current) _next(); } : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AdCard extends StatelessWidget {
  final Ad ad;
  final int index;
  final int total;

  /// Called when the ad's video has played to the end; null = loop it.
  final VoidCallback? onVideoEnd;

  /// Shown instead of the ad's own picture/video (admin preview of a new file).
  final Widget? mediaOverride;

  const AdCard({super.key, required this.ad, this.index = 0, this.total = 1, this.onVideoEnd, this.mediaOverride});

  @override
  Widget build(BuildContext context) {
    final c = Color(ad.color);
    final hasLink = ad.link.trim().isNotEmpty;
    final media = mediaOverride ??
        (!ad.hasMedia
            ? null
            : ad.isVideo
                ? AdVideo(key: ValueKey(ad.media), ad: ad, onEnd: onVideoEnd)
                : AdImage(key: ValueKey(ad.media), ad: ad));
    final hasText = ad.title.isNotEmpty || ad.text.isNotEmpty || hasLink;
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      color: c,
      child: InkWell(
        onTap: hasLink ? () => openAdLink(ad.link) : null,
        child: Ink(
          decoration: media != null
              ? BoxDecoration(color: c)
              : BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c, Color.lerp(c, Colors.black, .35)!],
                  ),
                ),
          child: Stack(fit: StackFit.expand, children: [
            if (media != null) IgnorePointer(child: media),
            if (media == null)
              Positioned(
                right: -18,
                bottom: -22,
                child: Icon(Icons.campaign, size: 120, color: Colors.white.withValues(alpha: .10)),
              ),
            if (media != null && hasText)
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [.35, 1],
                      colors: [Color(0x00000000), Color(0xB3000000)],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (media != null) const Spacer(),
                if (ad.title.isNotEmpty)
                  Text(ad.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          shadows: [Shadow(blurRadius: 4, color: Color(0x66000000))])),
                if (ad.text.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(ad.text,
                      maxLines: media != null || hasLink ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, height: 1.3, color: Colors.white.withValues(alpha: .92))),
                ],
                if (media == null) const Spacer() else const SizedBox(height: 8),
                Row(children: [
                  if (hasLink)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Text(ad.button.isNotEmpty ? ad.button : tr('ad_more'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c)),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const Spacer(),
                  if (total > 1 && total <= 10)
                    for (var n = 0; n < total; n++)
                      Container(
                        width: n == index ? 14 : 6,
                        height: 6,
                        margin: const EdgeInsets.only(left: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: n == index ? .95 : .45),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// An ad picture, from the phone's copy once it is downloaded.
class AdImage extends StatefulWidget {
  final Ad ad;
  const AdImage({super.key, required this.ad});
  @override
  State<AdImage> createState() => _AdImageState();
}

class _AdImageState extends State<AdImage> {
  late final Future<Object?> _file = cachedMediaFile(widget.ad.media, widget.ad.mediaPath);

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    return FutureBuilder<Object?>(
      future: _file,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return _MediaLoading(path: ad.mediaPath);
        return Image(
          image: mediaImage(snap.data, ad.media),
          fit: BoxFit.cover,
          errorBuilder: (_, e, _) => _MediaLoading(path: ad.mediaPath, error: 'rasm: $e'),
        );
      },
    );
  }
}

/// An ad video: plays by itself without sound; the client can turn the sound on.
class AdVideo extends StatefulWidget {
  final Ad ad;
  final VoidCallback? onEnd; // null = loop
  const AdVideo({super.key, required this.ad, this.onEnd});
  @override
  State<AdVideo> createState() => _AdVideoState();
}

class _AdVideoState extends State<AdVideo> {
  VideoPlayerController? _c;
  bool _ended = false;
  bool _sound = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final file = await cachedMediaFile(widget.ad.media, widget.ad.mediaPath);
    if (!mounted) return;
    final c = mediaVideo(file, widget.ad.media);
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.setLooping(widget.onEnd == null);
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.addListener(_onTick);
      setState(() => _c = c);
      await c.play();
    } catch (e) {
      await c.dispose();
      if (mounted) setState(() => _error = 'video: $e');
    }
  }

  String? _error;

  void _onTick() {
    final c = _c;
    if (c == null || _ended || widget.onEnd == null) return;
    final v = c.value;
    if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 200)) {
      _ended = true;
      widget.onEnd!();
    }
  }

  @override
  void dispose() {
    _c?.removeListener(_onTick);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) {
      return _MediaLoading(icon: Icons.play_circle_outline, path: widget.ad.mediaPath, error: _error);
    }
    return Stack(fit: StackFit.expand, children: [
      FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(width: c.value.size.width, height: c.value.size.height, child: VideoPlayer(c)),
      ),
      Positioned(
        top: 6,
        right: 6,
        child: IconButton.filledTonal(
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(backgroundColor: Colors.black38, foregroundColor: Colors.white),
          icon: Icon(_sound ? Icons.volume_up : Icons.volume_off, size: 20),
          onPressed: () {
            setState(() => _sound = !_sound);
            c.setVolume(_sound ? 1 : 0);
          },
        ),
      ),
    ]);
  }
}

/// Placeholder while a file loads. After a few seconds it also shows, in small
/// text, what the download is doing (to find out why a file does not appear).
class _MediaLoading extends StatefulWidget {
  final IconData icon;
  final String path;
  final String? error;
  const _MediaLoading({this.icon = Icons.image_outlined, this.path = '', this.error});
  @override
  State<_MediaLoading> createState() => _MediaLoadingState();
}

class _MediaLoadingState extends State<_MediaLoading> {
  Timer? _t;
  int _sec = 0;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() => _sec++));
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = [
      if (_sec >= 20) '${_sec}s · ${mediaStatus[widget.path] ?? '-'}',
      ?widget.error,
    ].join('\n');
    return Stack(fit: StackFit.expand, children: [
      Center(child: Icon(widget.icon, size: 48, color: Colors.white.withValues(alpha: .35))),
      if (info.isNotEmpty)
        Positioned(
          left: 10,
          right: 10,
          top: 8,
          child: Text(info,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Colors.white70)),
        ),
    ]);
  }
}

// ------------------------------------------------------------------ admin page

/// Admin: add, edit, hide and delete ads.
class AdsPage extends StatefulWidget {
  const AdsPage({super.key});
  @override
  State<AdsPage> createState() => _AdsPageState();
}

class _AdsPageState extends State<AdsPage> {
  late final Stream<List<Ad>> _ads = Repo.i.watchAds();

  Future<void> _edit([Ad? ad]) async {
    final r = await showDialog<_AdEdit>(context: context, builder: (_) => _AdDialog(ad: ad ?? const Ad()));
    if (r == null || !mounted) return;
    final progress = ValueNotifier<double?>(null);
    if (r.upload != null) {
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          content: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, p, _) => Column(mainAxisSize: MainAxisSize.min, children: [
              LinearProgressIndicator(value: p),
              const SizedBox(height: 12),
              Text(tr('ad_uploading', {'p': ((p ?? 0) * 100).round()})),
            ]),
          ),
        ),
      );
    }
    try {
      await Repo.i.saveAd(r.ad, upload: r.upload, removeMedia: r.remove, onProgress: (p) => progress.value = p);
      if (r.upload != null && mounted) Navigator.of(context).pop();
      if (mounted) showMsg(context, tr('saved'), color: const Color(0xFF1E7B45));
    } catch (e) {
      if (r.upload != null && mounted) Navigator.of(context).pop();
      if (mounted) showMsg(context, '${tr('error')}: $e', color: const Color(0xFFC62828));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr('ad_new')),
      ),
      body: StreamBuilder<List<Ad>>(
        stream: _ads,
        builder: (context, snap) {
          if (snap.hasError) return EmptyView('${tr('error')}: ${snap.error}');
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          return PageBody(
            maxWidth: 640,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
              Text(tr('ad_hint'), style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyView(tr('ad_empty'), icon: Icons.campaign_outlined),
              for (final ad in list) ...[
                Opacity(
                  opacity: ad.active ? 1 : .45,
                  child: SizedBox(height: adHeight([ad]), child: AdCard(ad: ad)),
                ),
                Row(children: [
                  Switch(value: ad.active, onChanged: (v) => Repo.i.setAdActive(ad, v)),
                  Text(tr('ad_active')),
                  const Spacer(),
                  IconButton(tooltip: tr('ad_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(ad)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFC62828)),
                    onPressed: () async {
                      if (await confirm(context, tr('ad_del_q'))) await Repo.i.deleteAd(ad);
                    },
                  ),
                ]),
                const SizedBox(height: 12),
              ],
            ]),
          );
        },
      ),
    );
  }
}

/// What the edit dialog returns.
class _AdEdit {
  final Ad ad;
  final AdUpload? upload;
  final bool remove;
  const _AdEdit(this.ad, this.upload, this.remove);
}

class _AdDialog extends StatefulWidget {
  final Ad ad;
  const _AdDialog({required this.ad});
  @override
  State<_AdDialog> createState() => _AdDialogState();
}

class _AdDialogState extends State<_AdDialog> {
  late final _title = TextEditingController(text: widget.ad.title);
  late final _text = TextEditingController(text: widget.ad.text);
  late final _link = TextEditingController(text: widget.ad.link);
  late final _button = TextEditingController(text: widget.ad.button);
  late int _color = widget.ad.color;
  AdUpload? _upload;
  bool _remove = false;

  /// The ad as it will look (media fields as they are now; a new file is
  /// shown through [_preview]).
  Ad get _value => Ad(
        id: widget.ad.id,
        title: _title.text.trim(),
        text: _text.text.trim(),
        color: _color,
        link: _link.text.trim(),
        button: _button.text.trim(),
        active: widget.ad.active,
        media: _remove ? '' : widget.ad.media,
        mediaType: _remove ? '' : widget.ad.mediaType,
        mediaPath: _remove ? '' : widget.ad.mediaPath,
      );

  Widget? get _preview {
    final u = _upload;
    if (u == null) return null;
    if (!u.isVideo) return Image.memory(u.bytes, fit: BoxFit.cover);
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.movie_outlined, color: Colors.white70, size: 40),
        Text(u.name, style: const TextStyle(color: Colors.white70), overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  Future<void> _pick(bool video) async {
    final f = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: video ? ['mp4'] : ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    final maxMb = video ? adVideoMaxMb : adImageMaxMb;
    if (bytes.length > maxMb * 1024 * 1024) {
      if (mounted) showMsg(context, tr('ad_too_big', {'mb': maxMb}), color: const Color(0xFFC62828));
      return;
    }
    var ext = f.name.split('.').last.toLowerCase();
    if (ext == 'jpeg') ext = 'jpg';
    setState(() {
      _upload = AdUpload(bytes, ext, f.name);
      _remove = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    final hasMedia = _upload != null || v.hasMedia;
    final ok = v.title.isNotEmpty || v.text.isNotEmpty || hasMedia;
    final previewHeight = hasMedia ? 190.0 : 132.0;
    return AlertDialog(
      title: Text(widget.ad.id.isEmpty ? tr('ad_new') : tr('ad_edit')),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: previewHeight, child: AdCard(ad: v, mediaOverride: _preview)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: () => _pick(false),
                icon: const Icon(Icons.image_outlined),
                label: Text(tr('ad_image')),
              ),
              OutlinedButton.icon(
                onPressed: () => _pick(true),
                icon: const Icon(Icons.videocam_outlined),
                label: Text(tr('ad_video')),
              ),
              if (hasMedia)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFC62828)),
                  onPressed: () => setState(() {
                    _upload = null;
                    _remove = widget.ad.hasMedia;
                  }),
                  icon: const Icon(Icons.close),
                  label: Text(tr('ad_media_remove')),
                ),
            ]),
            const SizedBox(height: 4),
            Text(tr('ad_media_hint', {'img': adImageMaxMb, 'vid': adVideoMaxMb}),
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              maxLength: 40,
              decoration: InputDecoration(labelText: tr('ad_title')),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _text,
              maxLength: 140,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(labelText: tr('ad_text')),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _link,
              decoration: InputDecoration(labelText: tr('ad_link'), hintText: 'https://…  /  +7 777 123 45 67'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _button,
              maxLength: 20,
              decoration: InputDecoration(labelText: tr('ad_button')),
              onChanged: (_) => setState(() {}),
            ),
            Text(tr('ad_color')),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in adColors)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color(c),
                      shape: BoxShape.circle,
                      border: Border.all(color: c == _color ? Colors.black : Colors.transparent, width: 3),
                    ),
                    child: c == _color ? const Icon(Icons.check, color: Colors.white, size: 20) : null,
                  ),
                ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
        FilledButton(
          onPressed: ok ? () => Navigator.pop(context, _AdEdit(v, _upload, _remove)) : null,
          child: Text(tr('save')),
        ),
      ],
    );
  }
}
