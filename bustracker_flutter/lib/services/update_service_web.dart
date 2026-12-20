import 'dart:convert';
import 'dart:js_interop';

import 'package:bustracker_flutter/services/update_service.dart';
import 'package:web/web.dart' as web;

/// The host's `/version.json`, which `flutter build web --build-name`
/// writes, and the page's reload.
UpdateSource platformUpdateSource() => const BrowserUpdateSource();

class BrowserUpdateSource implements UpdateSource {
  const BrowserUpdateSource();

  @override
  Future<String?> liveVersion() async {
    final response = await web.window
        .fetch('/version.json'.toJS, web.RequestInit(cache: 'no-store'))
        .toDart;
    if (!response.ok) return null;
    final text = (await response.text().toDart).toDart;
    final json = jsonDecode(text);
    return json is Map<String, dynamic> ? json['version'] as String? : null;
  }

  /// How long the fresh page may take before the reload goes ahead anyway.
  static const _refreshLimit = Duration(seconds: 3);

  /// Fetches the page past the browser's cache, whatever lifetime a CDN gave
  /// its stored copy, then reloads. The page alone is enough: a release
  /// names its scripts with its own version, so a fresh page starts the new
  /// build.
  @override
  void reload() {
    Future<void> refresh() async {
      try {
        await web.window
            .fetch('/'.toJS, web.RequestInit(cache: 'reload'))
            .toDart
            .timeout(_refreshLimit);
      } on Object {
        // The reload still goes ahead; at worst it starts the old build.
      }
    }

    refresh().whenComplete(() => web.window.location.reload());
  }
}
