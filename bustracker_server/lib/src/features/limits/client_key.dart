import 'dart:convert';
import 'dart:io' show InternetAddress, InternetAddressType;
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:serverpod/serverpod.dart';

/// What a request says about where it came from: the headers the proxy
/// sets, and the connection's own peer.
class ClientAddress {
  const ClientAddress({this.clientIp, this.forwardedFor, this.remote});

  /// Read from [request]; nothing for no request (a test session).
  factory ClientAddress.of(Request? request) {
    if (request == null) return const ClientAddress();
    final remote = request.connectionInfo.remote;
    return ClientAddress(
      clientIp: request.headers['x-client-ip']?.join(','),
      forwardedFor: request.headers['x-forwarded-for']?.join(','),
      // Port 0: an adapter that reports no connection.
      remote: remote.port == 0 ? null : remote.address.toString(),
    );
  }

  /// `X-Client-IP`: the client's address as Caddy worked it out. Caddy sets
  /// it on every proxied request, replacing whatever the client sent.
  final String? clientIp;

  /// `X-Forwarded-For`, every value joined with commas.
  final String? forwardedFor;

  /// The connection's peer address.
  final String? remote;

  /// The address that names the client; null when nothing does.
  ///
  /// `X-Client-IP` first. Without it, the rightmost `X-Forwarded-For`
  /// entry, which Caddy appends: everything to its left came from the
  /// caller and can be anything, so keying on it would hand a fresh
  /// allowance to every made-up value. Without either (no proxy, as in
  /// development) the connection's own peer.
  String? get address {
    final fromProxy = _lastEntry(clientIp) ?? _lastEntry(forwardedFor);
    if (fromProxy != null) return fromProxy;
    final peer = remote?.trim();
    return peer == null || peer.isEmpty ? null : peer;
  }
}

/// [session]'s [ClientAddress], from the request that carried it.
ClientAddress clientAddressOf(Session session) =>
    ClientAddress.of(session.request);

/// Who is asking, for counting their calls; null when nothing identifies
/// the client.
///
/// An IPv4 address stands for itself; an IPv6 address for its /64, since
/// one household or phone is handed a whole /64. Hashed with a salt drawn
/// once per process, so the address itself is never kept, and a key means
/// nothing outside this process.
String? clientKey(ClientAddress client) {
  final address = client.address;
  if (address == null) return null;
  return _hash(_group(address, ipv6PrefixBytes: 8).text);
}

/// Who is asking, for what many /64s must share: open live streams, and the
/// costlier calls on top of [clientKey]'s own allowance. Null when nothing
/// identifies the client.
///
/// As [clientKey], but an IPv6 address stands for its /56: whoever holds a
/// /56 or a /48 holds many /64s, and could otherwise take an allowance per
/// /64. [ipv6] says which kind of group it is: an IPv4 group is the client
/// itself, and a /56 gets more than one client.
({String key, bool ipv6})? clientGroup(ClientAddress client) {
  final address = client.address;
  if (address == null) return null;
  final group = _group(address, ipv6PrefixBytes: 7);
  return (key: _hash(group.text), ipv6: group.ipv6);
}

final List<int> _salt = () {
  final random = math.Random.secure();
  return List<int>.generate(32, (_) => random.nextInt(256));
}();

String _hash(String group) =>
    sha256.convert([..._salt, ...utf8.encode(group)]).toString();

String? _lastEntry(String? header) => header
    ?.split(',')
    .map((entry) => entry.trim())
    .where((entry) => entry.isNotEmpty)
    .lastOrNull;

/// [address] as the group it is counted in: IPv4 as it is, IPv6 as its
/// first [ipv6PrefixBytes] bytes (an IPv4-mapped one as its IPv4 address),
/// anything unparseable as it was given.
({String text, bool ipv6}) _group(
  String address, {
  required int ipv6PrefixBytes,
}) {
  var bare = address;
  if (bare.startsWith('[') && bare.endsWith(']')) {
    bare = bare.substring(1, bare.length - 1);
  }
  final zone = bare.indexOf('%');
  if (zone >= 0) bare = bare.substring(0, zone);
  final parsed = InternetAddress.tryParse(bare);
  if (parsed == null) return (text: address.toLowerCase(), ipv6: false);
  if (parsed.type == InternetAddressType.IPv4) {
    return (text: parsed.address, ipv6: false);
  }
  final bytes = parsed.rawAddress;
  final mapped =
      bytes.take(10).every((b) => b == 0) &&
      bytes[10] == 0xff &&
      bytes[11] == 0xff;
  if (mapped) return (text: bytes.skip(12).join('.'), ipv6: false);
  final prefix = [
    for (final b in bytes.take(ipv6PrefixBytes))
      b.toRadixString(16).padLeft(2, '0'),
  ].join();
  return (text: '$prefix/${ipv6PrefixBytes * 8}', ipv6: true);
}
