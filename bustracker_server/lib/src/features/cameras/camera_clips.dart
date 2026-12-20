import 'dart:io' show Platform, stderr;

/// Where camera clips are served from, as the deployment sets it.
///
/// The clip route (`/cams/<id>.mp4`) answers on the API server whatever this
/// says. In production clips are reached on their own hostname, which goes
/// straight to the server without Cloudflare (whose free plan may not serve
/// video); Caddy decides which hostnames reach `/cams/*.mp4`. This only
/// tells the app whether to offer clips, and where to fetch them.
abstract final class CameraClips {
  /// The environment variable naming the base URL, e.g.
  /// `https://media.londonbustracker.co.uk`.
  static const String environmentKey = 'BUSTRACKER_CLIPS_BASE_URL';

  /// This process's base URL, read once when first asked; null, meaning
  /// clips are off, when [environmentKey] is unset, empty or not an http
  /// or https URL.
  static final String? baseUrl = () {
    final asked = Platform.environment[environmentKey];
    final url = baseUrlFrom(Platform.environment);
    if (asked != null && asked.trim().isNotEmpty && url == null) {
      stderr.writeln('$environmentKey=$asked ignored: not an http(s) URL.');
    }
    return url;
  }();

  /// The base URL [environment] gives, without a trailing slash; null when
  /// it gives none, or one that is not an absolute http or https URL with
  /// a host and nothing after the path.
  static String? baseUrlFrom(Map<String, String> environment) {
    final asked = environment[environmentKey]?.trim() ?? '';
    if (asked.isEmpty) return null;
    final url = Uri.tryParse(asked);
    if (url == null ||
        !(url.scheme == 'https' || url.scheme == 'http') ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment) {
      return null;
    }
    final text = url.toString();
    return text.endsWith('/') ? text.substring(0, text.length - 1) : text;
  }
}
