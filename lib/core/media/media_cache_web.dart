import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

final mediaStatus = <String, String>{};

/// Web: no local files; the browser loads the URL itself.
Future<Object?> cachedMediaFile(String url, String path) async => null;

Future<void> cleanMediaCache(Iterable<String> keepPaths) async {}

ImageProvider mediaImage(Object? file, String url) => NetworkImage(url);

VideoPlayerController mediaVideo(Object? file, String url) => VideoPlayerController.networkUrl(Uri.parse(url));
