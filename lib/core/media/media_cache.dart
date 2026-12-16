// Keeps ad pictures/videos on the phone, so each client downloads a file
// only once (not on every app start). On the web nothing is cached.
export 'media_cache_web.dart' if (dart.library.io) 'media_cache_io.dart';
