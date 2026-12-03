// The one place that decides where on-disk caches live.
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The app cache directory (iOS Library/Caches, Android cacheDir): survives
/// restarts, is not backed up, and the OS may free it when space runs low.
///
/// Where the platform has none (widget tests) it falls back to a fresh temp
/// folder per process, so callers need no guard and one test run never sees
/// files a previous run left behind.
Future<Directory> appCacheDir() async {
  try {
    return await getApplicationCacheDirectory();
  } catch (_) {
    return _fallback ??= Directory.systemTemp.createTempSync('mirlotalk_cache');
  }
}

Directory? _fallback;
