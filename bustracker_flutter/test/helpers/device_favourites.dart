import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';

import 'fake_network_endpoint.dart';

/// Favourites already on the device, as an earlier run stored them, for
/// [preferences] to hand to `pumpApp`. Stops and lines come from the
/// network fake's catalogue.
class DeviceFavourites {
  DeviceFavourites(this._network);

  final FakeNetworkEndpoint _network;
  final _stops = <Object>[];
  final _routes = <Object>[];

  void addStop(String naptanId) =>
      _stops.add(_network.stops[naptanId]!.toJson());

  void addRoute(String lineId, {RouteDirection? direction}) => _routes.add({
    'line': _network.lineById(lineId)!.toJson(),
    'direction': direction?.name,
  });

  /// Stores [entry] among the stops as it is, such as one this version of
  /// the app cannot read.
  void addRawStop(Object entry) => _stops.add(entry);

  /// Stores [entry] among the routes as it is.
  void addRawRoute(Object entry) => _routes.add(entry);

  /// The device's stored preferences holding these favourites, in the
  /// format [FavouritesService] stores.
  Map<String, Object> get preferences => {
    FavouritesService.storageKey: jsonEncode({
      'stops': _stops,
      'routes': _routes,
    }),
  };
}
