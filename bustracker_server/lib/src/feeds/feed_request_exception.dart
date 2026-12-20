/// [url] with the value of the query parameter [key] replaced, safe to log.
Uri redactQuery(Uri url, String key) {
  if (!url.queryParameters.containsKey(key)) return url;
  return url.replace(
    queryParameters: {...url.queryParameters, key: 'REDACTED'},
  );
}

/// A feed request that did not produce a usable response.
///
/// [url] is always redacted ([redactQuery]), so this is safe to log whole.
abstract class FeedRequestException implements Exception {
  const FeedRequestException(
    this.message, {
    required this.url,
    this.statusCode,
  });

  final String message;

  final Uri url;

  final int? statusCode;

  @override
  String toString() => '$runtimeType: $message for $url';
}
