import 'dart:async';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

Directory? _dir;
final _loading = <String, Future<Object?>>{};

/// What happened while getting each file (shown on the ad while it waits).
final mediaStatus = <String, String>{};
void _st(String path, String s) => mediaStatus[path] = s;

Future<Directory> _cacheDir() async {
  final d = _dir ?? Directory('${(await getApplicationSupportDirectory()).path}/ad_media');
  if (!await d.exists()) await d.create(recursive: true);
  return _dir = d;
}

String _fileName(String path) => path.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

/// The local copy of an ad file (a [File]), downloading it the first time.
/// Returns null if it cannot be downloaded; then the caller uses the URL.
Future<Object?> cachedMediaFile(String url, String path) {
  if (url.isEmpty || path.isEmpty) return Future.value(null);
  // Block body on purpose: `=> _loading.remove(path)` would return this very
  // future to whenComplete, which then waits for itself forever.
  return _loading[path] ??= _download(url, path).whenComplete(() {
    _loading.remove(path);
  });
}

Future<Object?> _download(String url, String path) async {
  try {
    _st(path, 'papka');
    final dir = await _cacheDir().timeout(const Duration(seconds: 10));
    final f = File('${dir.path}/${_fileName(path)}');
    if (await f.exists() && await f.length() > 0) {
      _st(path, 'ok (${await f.length()} b)');
      return f;
    }
    final tmp = File('${f.path}.part');
    // 1) Firebase's own downloader (phone's native network stack), 2) plain HTTP.
    if (await _viaStorage(path, tmp) || await _viaHttp(url, path, tmp)) {
      final done = await tmp.rename(f.path);
      _st(path, 'ok (${await done.length()} b)');
      return done;
    }
    return null;
  } catch (e) {
    _st(path, 'xato: $e');
    return null;
  }
}

Future<bool> _viaStorage(String path, File tmp) async {
  try {
    _st(path, 'storage...');
    await FirebaseStorage.instance.ref(path).writeToFile(tmp).timeout(const Duration(seconds: 60));
    return await tmp.exists() && await tmp.length() > 0;
  } catch (e) {
    _st(path, 'storage xato: $e');
    return false;
  }
}

Future<bool> _viaHttp(String url, String path, File tmp) async {
  final before = mediaStatus[path] ?? '';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    _st(path, '$before\nhttp...');
    final res = await (await client.getUrl(Uri.parse(url))).close().timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      _st(path, '$before\nhttp ${res.statusCode}');
      return false;
    }
    await res.pipe(tmp.openWrite()).timeout(const Duration(seconds: 90));
    return await tmp.length() > 0;
  } catch (e) {
    _st(path, '$before\nhttp xato: $e');
    return false;
  } finally {
    client.close(force: true);
  }
}

/// Deletes downloaded files of ads that are no longer shown.
Future<void> cleanMediaCache(Iterable<String> keepPaths) async {
  try {
    final keep = keepPaths.map(_fileName).toSet();
    await for (final e in (await _cacheDir()).list()) {
      final name = e.uri.pathSegments.last;
      if (e is File && !name.endsWith('.part') && !keep.contains(name)) await e.delete();
    }
  } catch (_) {}
}

ImageProvider mediaImage(Object? file, String url) => file is File ? FileImage(file) : NetworkImage(url);

VideoPlayerController mediaVideo(Object? file, String url) =>
    file is File ? VideoPlayerController.file(file) : VideoPlayerController.networkUrl(Uri.parse(url));
