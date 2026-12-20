import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Lines by the start of their name and stops by name, from the server.
///
/// Every call goes through [ApiService.request], so the server's limits
/// hold it off as they do elsewhere.
class SearchService {
  SearchService({ApiService? api}) : _api = api ?? locator<ApiService>();

  final ApiService _api;

  /// The fewest characters, trimmed, the server searches for; a shorter query
  /// finds nothing (a copy of `SearchEndpoint.minQueryLength`).
  static const minQueryLength = 2;

  /// Where the map's camera last rested, for searching near it while the
  /// rider's location is not known: central London, around Charing Cross,
  /// until the map screen sets it.
  final mapCentre = ValueNotifier<LatLng>(const LatLng(51.5074, -0.1278));

  /// The lines and stops matching [query], stops nearest ([nearLat],
  /// [nearLon]) first when both are given.
  Future<SearchResults> search(
    String query, {
    double? nearLat,
    double? nearLon,
  }) => _api.request(
    () => _api.client.search.search(query, nearLat: nearLat, nearLon: nearLon),
  );
}
