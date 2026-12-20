/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:bustracker_server/src/generated/features/live/live_subscription.dart'
    as _im00ldqz;
import 'package:bustracker_server/src/generated/features/network/route_direction.dart'
    as _izgzsnlk;
import 'package:bustracker_server/src/generated/future_calls.dart' as _imsev50l;
import 'package:serverpod/serverpod.dart' as _is;
import '../features/arrivals/arrivals_endpoint.dart' as _ils2p0we;
import '../features/cameras/cameras_endpoint.dart' as _i5q7e65z;
import '../features/line_status/line_status_endpoint.dart' as _i0mobjwf;
import '../features/live/live_endpoint.dart' as _icceijdi;
import '../features/network/network_endpoint.dart' as _ic2lrowy;
import '../features/search/search_endpoint.dart' as _ioe0tb41;
import '../features/status/status_endpoint.dart' as _iwwegfni;
export 'future_calls.dart' show ServerpodFutureCallsGetter;

class Endpoints extends _is.EndpointDispatch {
  @override
  void initializeEndpoints(_is.Server server) {
    initializeOwnEndpoints(server);
  }

  @override
  void initializeOwnEndpoints(_is.Server server) {
    var endpoints = <String, _is.Endpoint>{
      'arrivals': _ils2p0we.ArrivalsEndpoint()
        ..initialize(
          server,
          'arrivals',
          null,
        ),
      'cameras': _i5q7e65z.CamerasEndpoint()
        ..initialize(
          server,
          'cameras',
          null,
        ),
      'lineStatus': _i0mobjwf.LineStatusEndpoint()
        ..initialize(
          server,
          'lineStatus',
          null,
        ),
      'live': _icceijdi.LiveEndpoint()
        ..initialize(
          server,
          'live',
          null,
        ),
      'network': _ic2lrowy.NetworkEndpoint()
        ..initialize(
          server,
          'network',
          null,
        ),
      'search': _ioe0tb41.SearchEndpoint()
        ..initialize(
          server,
          'search',
          null,
        ),
      'status': _iwwegfni.StatusEndpoint()
        ..initialize(
          server,
          'status',
          null,
        ),
    };
    connectors['arrivals'] = _is.EndpointConnector(
      name: 'arrivals',
      endpoint: endpoints['arrivals']!,
      methodConnectors: {
        'atStop': _is.MethodConnector(
          name: 'atStop',
          params: {
            'naptanId': _is.ParameterDescription(
              name: 'naptanId',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['arrivals'] as _ils2p0we.ArrivalsEndpoint).atStop(
                    session,
                    params['naptanId'],
                  ),
        ),
        'nearbyArrivals': _is.MethodConnector(
          name: 'nearbyArrivals',
          params: {
            'naptanIds': _is.ParameterDescription(
              name: 'naptanIds',
              type: _is.getType<List<String>>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['arrivals'] as _ils2p0we.ArrivalsEndpoint)
                  .nearbyArrivals(
                    session,
                    params['naptanIds'],
                  ),
        ),
        'forBus': _is.MethodConnector(
          name: 'forBus',
          params: {
            'plate': _is.ParameterDescription(
              name: 'plate',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['arrivals'] as _ils2p0we.ArrivalsEndpoint).forBus(
                    session,
                    params['plate'],
                  ),
        ),
      },
    );
    connectors['cameras'] = _is.EndpointConnector(
      name: 'cameras',
      endpoint: endpoints['cameras']!,
      methodConnectors: {
        'all': _is.MethodConnector(
          name: 'all',
          params: {
            'knownVersion': _is.ParameterDescription(
              name: 'knownVersion',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['cameras'] as _i5q7e65z.CamerasEndpoint).all(
                    session,
                    knownVersion: params['knownVersion'],
                  ),
        ),
        'alongRoute': _is.MethodConnector(
          name: 'alongRoute',
          params: {
            'lineId': _is.ParameterDescription(
              name: 'lineId',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'direction': _is.ParameterDescription(
              name: 'direction',
              type: _is.getType<_izgzsnlk.RouteDirection>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['cameras'] as _i5q7e65z.CamerasEndpoint)
                  .alongRoute(
                    session,
                    params['lineId'],
                    params['direction'],
                  ),
        ),
      },
    );
    connectors['lineStatus'] = _is.EndpointConnector(
      name: 'lineStatus',
      endpoint: endpoints['lineStatus']!,
      methodConnectors: {
        'disruptions': _is.MethodConnector(
          name: 'disruptions',
          params: {
            'lineIds': _is.ParameterDescription(
              name: 'lineIds',
              type: _is.getType<List<String>>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['lineStatus'] as _i0mobjwf.LineStatusEndpoint)
                      .disruptions(
                        session,
                        params['lineIds'],
                      ),
        ),
      },
    );
    connectors['live'] = _is.EndpointConnector(
      name: 'live',
      endpoint: endpoints['live']!,
      methodConnectors: {
        'lineVehicles': _is.MethodConnector(
          name: 'lineVehicles',
          params: {
            'lineId': _is.ParameterDescription(
              name: 'lineId',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['live'] as _icceijdi.LiveEndpoint).lineVehicles(
                    session,
                    params['lineId'],
                  ),
        ),
        'subscribe': _is.MethodStreamConnector(
          name: 'subscribe',
          params: {},
          streamParams: {
            'subscriptions':
                _is.StreamParameterDescription<_im00ldqz.LiveSubscription>(
                  name: 'subscriptions',
                  nullable: false,
                ),
          },
          returnType: _is.MethodStreamReturnType.streamType,
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
                Map<String, Stream> streamParams,
              ) => (endpoints['live'] as _icceijdi.LiveEndpoint).subscribe(
                session,
                streamParams['subscriptions']!
                    .cast<_im00ldqz.LiveSubscription>(),
              ),
        ),
      },
    );
    connectors['network'] = _is.EndpointConnector(
      name: 'network',
      endpoint: endpoints['network']!,
      methodConnectors: {
        'lines': _is.MethodConnector(
          name: 'lines',
          params: {},
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['network'] as _ic2lrowy.NetworkEndpoint)
                  .lines(session),
        ),
        'routeShape': _is.MethodConnector(
          name: 'routeShape',
          params: {
            'lineId': _is.ParameterDescription(
              name: 'lineId',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'direction': _is.ParameterDescription(
              name: 'direction',
              type: _is.getType<_izgzsnlk.RouteDirection>(),
              nullable: false,
            ),
            'knownVersion': _is.ParameterDescription(
              name: 'knownVersion',
              type: _is.getType<String?>(),
              nullable: true,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['network'] as _ic2lrowy.NetworkEndpoint)
                  .routeShape(
                    session,
                    params['lineId'],
                    params['direction'],
                    knownVersion: params['knownVersion'],
                  ),
        ),
        'stopsInBounds': _is.MethodConnector(
          name: 'stopsInBounds',
          params: {
            'minLat': _is.ParameterDescription(
              name: 'minLat',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'minLon': _is.ParameterDescription(
              name: 'minLon',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'maxLat': _is.ParameterDescription(
              name: 'maxLat',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'maxLon': _is.ParameterDescription(
              name: 'maxLon',
              type: _is.getType<double>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['network'] as _ic2lrowy.NetworkEndpoint)
                  .stopsInBounds(
                    session,
                    params['minLat'],
                    params['minLon'],
                    params['maxLat'],
                    params['maxLon'],
                  ),
        ),
        'stop': _is.MethodConnector(
          name: 'stop',
          params: {
            'naptanId': _is.ParameterDescription(
              name: 'naptanId',
              type: _is.getType<String>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['network'] as _ic2lrowy.NetworkEndpoint).stop(
                    session,
                    params['naptanId'],
                  ),
        ),
        'routeStops': _is.MethodConnector(
          name: 'routeStops',
          params: {
            'lineId': _is.ParameterDescription(
              name: 'lineId',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'direction': _is.ParameterDescription(
              name: 'direction',
              type: _is.getType<_izgzsnlk.RouteDirection>(),
              nullable: false,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['network'] as _ic2lrowy.NetworkEndpoint)
                  .routeStops(
                    session,
                    params['lineId'],
                    params['direction'],
                  ),
        ),
        'stopSummaries': _is.MethodConnector(
          name: 'stopSummaries',
          params: {
            'minLat': _is.ParameterDescription(
              name: 'minLat',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'minLon': _is.ParameterDescription(
              name: 'minLon',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'maxLat': _is.ParameterDescription(
              name: 'maxLat',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'maxLon': _is.ParameterDescription(
              name: 'maxLon',
              type: _is.getType<double>(),
              nullable: false,
            ),
            'limit': _is.ParameterDescription(
              name: 'limit',
              type: _is.getType<int?>(),
              nullable: true,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['network'] as _ic2lrowy.NetworkEndpoint)
                  .stopSummaries(
                    session,
                    params['minLat'],
                    params['minLon'],
                    params['maxLat'],
                    params['maxLon'],
                    limit: params['limit'],
                  ),
        ),
      },
    );
    connectors['search'] = _is.EndpointConnector(
      name: 'search',
      endpoint: endpoints['search']!,
      methodConnectors: {
        'search': _is.MethodConnector(
          name: 'search',
          params: {
            'query': _is.ParameterDescription(
              name: 'query',
              type: _is.getType<String>(),
              nullable: false,
            ),
            'nearLat': _is.ParameterDescription(
              name: 'nearLat',
              type: _is.getType<double?>(),
              nullable: true,
            ),
            'nearLon': _is.ParameterDescription(
              name: 'nearLon',
              type: _is.getType<double?>(),
              nullable: true,
            ),
          },
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async =>
                  (endpoints['search'] as _ioe0tb41.SearchEndpoint).search(
                    session,
                    params['query'],
                    nearLat: params['nearLat'],
                    nearLon: params['nearLon'],
                  ),
        ),
      },
    );
    connectors['status'] = _is.EndpointConnector(
      name: 'status',
      endpoint: endpoints['status']!,
      methodConnectors: {
        'health': _is.MethodConnector(
          name: 'health',
          params: {},
          call:
              (
                _is.Session session,
                Map<String, dynamic> params,
              ) async => (endpoints['status'] as _iwwegfni.StatusEndpoint)
                  .health(session),
        ),
      },
    );
  }

  @override
  _is.FutureCallDispatch? get futureCalls {
    return _imsev50l.FutureCalls();
  }
}
