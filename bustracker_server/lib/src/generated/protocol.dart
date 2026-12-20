/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member
// ignore_for_file: dead_code, unnecessary_type_check

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:bustracker_server/src/generated/features/network/bus_line.dart'
    as _inx8v3xs;
import 'package:bustracker_server/src/generated/features/network/stop_summary.dart'
    as _i72zeeic;
import 'package:serverpod/protocol.dart' as _isp;
import 'package:serverpod/serverpod.dart' as _is;
import 'features/arrivals/arrivals_unavailable_exception.dart' as _i7jyhp0n;
import 'features/arrivals/bus_journey.dart' as _iwdtqhhy;
import 'features/arrivals/nearby_arrivals.dart' as _i6h7xqb4;
import 'features/arrivals/stop_arrival.dart' as _iirlq9cr;
import 'features/arrivals/stop_arrivals.dart' as _i9ovxn8d;
import 'features/arrivals/upcoming_call.dart' as _inyxtwot;
import 'features/cameras/camera_list.dart' as _iwawncm9;
import 'features/cameras/route_camera.dart' as _i3dvc0i3;
import 'features/cameras/route_cameras.dart' as _ird23y2p;
import 'features/cameras/traffic_camera.dart' as _iurzo3ed;
import 'features/limits/rate_limited_exception.dart' as _irgaouay;
import 'features/line_status/line_disruption.dart' as _ib6pfjtz;
import 'features/line_status/line_statuses.dart' as _i5k1sh9z;
import 'features/live/live_poller_lease.dart' as _iyhghvh7;
import 'features/live/live_snapshot.dart' as _ifcsa3b4;
import 'features/live/live_subscription.dart' as _icnvzn87;
import 'features/live/live_update.dart' as _ihzfx5rn;
import 'features/live/live_vehicle.dart' as _i558ehkx;
import 'features/live/live_vehicle_flag.dart' as _i8tgrr7g;
import 'features/live/too_many_streams_exception.dart' as _ipcoex3h;
import 'features/network/bus_line.dart' as _ipfk4w19;
import 'features/network/bus_stop.dart' as _i2dxnout;
import 'features/network/invalid_bounds_exception.dart' as _iwnppmpa;
import 'features/network/route_direction.dart' as _i425sv4u;
import 'features/network/route_shape.dart' as _i41f15ws;
import 'features/network/route_stops.dart' as _imxme98c;
import 'features/network/stop_detail.dart' as _ifaiqgc4;
import 'features/network/stop_line.dart' as _i3k7zt88;
import 'features/network/stop_summary.dart' as _ism1xpku;
import 'features/network/stops_in_bounds.dart' as _iycjgh7m;
import 'features/search/search_results.dart' as _i1aicigu;
import 'features/status/server_status.dart' as _ixkulw1u;
export 'features/arrivals/arrivals_unavailable_exception.dart';
export 'features/arrivals/bus_journey.dart';
export 'features/arrivals/nearby_arrivals.dart';
export 'features/arrivals/stop_arrival.dart';
export 'features/arrivals/stop_arrivals.dart';
export 'features/arrivals/upcoming_call.dart';
export 'features/cameras/camera_list.dart';
export 'features/cameras/route_camera.dart';
export 'features/cameras/route_cameras.dart';
export 'features/cameras/traffic_camera.dart';
export 'features/limits/rate_limited_exception.dart';
export 'features/line_status/line_disruption.dart';
export 'features/line_status/line_statuses.dart';
export 'features/live/live_poller_lease.dart';
export 'features/live/live_snapshot.dart';
export 'features/live/live_subscription.dart';
export 'features/live/live_update.dart';
export 'features/live/live_vehicle.dart';
export 'features/live/live_vehicle_flag.dart';
export 'features/live/too_many_streams_exception.dart';
export 'features/network/bus_line.dart';
export 'features/network/bus_stop.dart';
export 'features/network/invalid_bounds_exception.dart';
export 'features/network/route_direction.dart';
export 'features/network/route_shape.dart';
export 'features/network/route_stops.dart';
export 'features/network/stop_detail.dart';
export 'features/network/stop_line.dart';
export 'features/network/stop_summary.dart';
export 'features/network/stops_in_bounds.dart';
export 'features/search/search_results.dart';
export 'features/status/server_status.dart';

class Protocol extends _is.DatabaseSerializationManager
    implements _is.DatabaseProtocolDeserializationProvider {
  Protocol._();

  factory Protocol() => _instance;

  static final Protocol _instance = Protocol._();

  @override
  _is.ProtocolDeserialization get deserializationMetadata =>
      _is.ProtocolDeserialization.cached(
        this,
        types: const [
          _is.getType<_i7jyhp0n.ArrivalsUnavailableException>,
          _is.getType<_iwdtqhhy.BusJourney>,
          _is.getType<_i6h7xqb4.NearbyArrivals>,
          _is.getType<_iirlq9cr.StopArrival>,
          _is.getType<_i9ovxn8d.StopArrivals>,
          _is.getType<_inyxtwot.UpcomingCall>,
          _is.getType<_iwawncm9.CameraList>,
          _is.getType<_i3dvc0i3.RouteCamera>,
          _is.getType<_ird23y2p.RouteCameras>,
          _is.getType<_iurzo3ed.TrafficCamera>,
          _is.getType<_irgaouay.RateLimitedException>,
          _is.getType<_ib6pfjtz.LineDisruption>,
          _is.getType<_i5k1sh9z.LineStatuses>,
          _is.getType<_iyhghvh7.LivePollerLease>,
          _is.getType<_ifcsa3b4.LiveSnapshot>,
          _is.getType<_icnvzn87.LiveSubscription>,
          _is.getType<_ihzfx5rn.LiveUpdate>,
          _is.getType<_i558ehkx.LiveVehicle>,
          _is.getType<_i8tgrr7g.LiveVehicleFlag>,
          _is.getType<_ipcoex3h.TooManyStreamsException>,
          _is.getType<_ipfk4w19.BusLine>,
          _is.getType<_i2dxnout.BusStop>,
          _is.getType<_iwnppmpa.InvalidBoundsException>,
          _is.getType<_i425sv4u.RouteDirection>,
          _is.getType<_i41f15ws.RouteShape>,
          _is.getType<_imxme98c.RouteStops>,
          _is.getType<_ifaiqgc4.StopDetail>,
          _is.getType<_i3k7zt88.StopLine>,
          _is.getType<_ism1xpku.StopSummary>,
          _is.getType<_iycjgh7m.StopsInBounds>,
          _is.getType<_i1aicigu.SearchResults>,
          _is.getType<_ixkulw1u.ServerStatus>,
          _is.getType<_i7jyhp0n.ArrivalsUnavailableException?>,
          _is.getType<_iwdtqhhy.BusJourney?>,
          _is.getType<_i6h7xqb4.NearbyArrivals?>,
          _is.getType<_iirlq9cr.StopArrival?>,
          _is.getType<_i9ovxn8d.StopArrivals?>,
          _is.getType<_inyxtwot.UpcomingCall?>,
          _is.getType<_iwawncm9.CameraList?>,
          _is.getType<_i3dvc0i3.RouteCamera?>,
          _is.getType<_ird23y2p.RouteCameras?>,
          _is.getType<_iurzo3ed.TrafficCamera?>,
          _is.getType<_irgaouay.RateLimitedException?>,
          _is.getType<_ib6pfjtz.LineDisruption?>,
          _is.getType<_i5k1sh9z.LineStatuses?>,
          _is.getType<_iyhghvh7.LivePollerLease?>,
          _is.getType<_ifcsa3b4.LiveSnapshot?>,
          _is.getType<_icnvzn87.LiveSubscription?>,
          _is.getType<_ihzfx5rn.LiveUpdate?>,
          _is.getType<_i558ehkx.LiveVehicle?>,
          _is.getType<_i8tgrr7g.LiveVehicleFlag?>,
          _is.getType<_ipcoex3h.TooManyStreamsException?>,
          _is.getType<_ipfk4w19.BusLine?>,
          _is.getType<_i2dxnout.BusStop?>,
          _is.getType<_iwnppmpa.InvalidBoundsException?>,
          _is.getType<_i425sv4u.RouteDirection?>,
          _is.getType<_i41f15ws.RouteShape?>,
          _is.getType<_imxme98c.RouteStops?>,
          _is.getType<_ifaiqgc4.StopDetail?>,
          _is.getType<_i3k7zt88.StopLine?>,
          _is.getType<_ism1xpku.StopSummary?>,
          _is.getType<_iycjgh7m.StopsInBounds?>,
          _is.getType<_i1aicigu.SearchResults?>,
          _is.getType<_ixkulw1u.ServerStatus?>,
          _is.getType<List<_inyxtwot.UpcomingCall>>,
          _is.getType<List<_i9ovxn8d.StopArrivals?>>,
          _is.getType<List<_iirlq9cr.StopArrival>>,
          _is.getType<List<_iurzo3ed.TrafficCamera>>,
          _is.getType<List<_i3dvc0i3.RouteCamera>>,
          _is.getType<List<_ib6pfjtz.LineDisruption>>,
          _is.getType<List<_i558ehkx.LiveVehicle>>,
          _is.getType<List<String>>,
          _is.getType<List<String>?>,
          _is.getType<List<_i8tgrr7g.LiveVehicleFlag>>,
          _is.getType<List<double>>,
          _is.getType<List<_i2dxnout.BusStop>>,
          _is.getType<List<double?>>,
          _is.getType<List<_i3k7zt88.StopLine>>,
          _is.getType<List<_ipfk4w19.BusLine>>,
          _is.getType<List<_ism1xpku.StopSummary>>,
          _is.getType<List<String>>,
          _is.getType<List<_inx8v3xs.BusLine>>,
          _is.getType<List<_i72zeeic.StopSummary>>,
        ],
        modules: const [_isp.Protocol.new],
        classNames: const [
          'ArrivalsUnavailableException',
          'BusJourney',
          'NearbyArrivals',
          'StopArrival',
          'StopArrivals',
          'UpcomingCall',
          'CameraList',
          'RouteCamera',
          'RouteCameras',
          'TrafficCamera',
          'RateLimitedException',
          'LineDisruption',
          'LineStatuses',
          'LivePollerLease',
          'LiveSnapshot',
          'LiveSubscription',
          'LiveUpdate',
          'LiveVehicle',
          'LiveVehicleFlag',
          'TooManyStreamsException',
          'BusLine',
          'BusStop',
          'InvalidBoundsException',
          'RouteDirection',
          'RouteShape',
          'RouteStops',
          'StopDetail',
          'StopLine',
          'StopSummary',
          'StopsInBounds',
          'SearchResults',
          'ServerStatus',
        ],
      );

  static List<_isp.TableDefinition> get targetTableDefinitions => [
    ..._ownTableDefinitions,
    ..._isp.Protocol.targetTableDefinitions,
  ];

  static List<_isp.TableDefinition> get _ownTableDefinitions => [
    _isp.TableDefinition(
      name: 'bus_line',
      dartName: 'BusLine',
      schema: 'public',
      module: 'bustracker',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'lineId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'updatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'bus_line_line_id_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lineId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'bus_stop',
      dartName: 'BusStop',
      schema: 'public',
      module: 'bustracker',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'naptanId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'stopLetter',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'towards',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'lat',
          columnType: _isp.ColumnType.doublePrecision,
          isNullable: false,
          dartType: 'double',
        ),
        _isp.ColumnDefinition(
          name: 'lon',
          columnType: _isp.ColumnType.doublePrecision,
          isNullable: false,
          dartType: 'double',
        ),
        _isp.ColumnDefinition(
          name: 'updatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'bus_stop_naptan_id_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'naptanId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'bus_stop_lat_lon_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lat',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lon',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'live_poller_lease',
      dartName: 'LivePollerLease',
      schema: 'public',
      module: 'bustracker',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'holder',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'expiresAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'live_poller_lease_name_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'name',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'route_shape',
      dartName: 'RouteShape',
      schema: 'public',
      module: 'bustracker',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'lineId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'direction',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'protocol:RouteDirection',
        ),
        _isp.ColumnDefinition(
          name: 'points',
          columnType: _isp.ColumnType.json,
          isNullable: false,
          dartType: 'List<double>',
        ),
        _isp.ColumnDefinition(
          name: 'stopNaptanIds',
          columnType: _isp.ColumnType.json,
          isNullable: false,
          dartType: 'List<String>',
        ),
        _isp.ColumnDefinition(
          name: 'version',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'updatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
        _isp.ColumnDefinition(
          name: 'terminusNaptanIds',
          columnType: _isp.ColumnType.json,
          isNullable: true,
          dartType: 'List<String>?',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'route_shape_line_direction_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lineId',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'direction',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
    _isp.TableDefinition(
      name: 'traffic_camera',
      dartName: 'TrafficCamera',
      schema: 'public',
      module: 'bustracker',
      columns: [
        _isp.ColumnDefinition(
          name: 'id',
          columnType: _isp.ColumnType.bigint,
          isNullable: false,
          dartType: 'int?',
          columnDefault: 'serial',
        ),
        _isp.ColumnDefinition(
          name: 'cameraId',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'name',
          columnType: _isp.ColumnType.text,
          isNullable: false,
          dartType: 'String',
        ),
        _isp.ColumnDefinition(
          name: 'view',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'lat',
          columnType: _isp.ColumnType.doublePrecision,
          isNullable: false,
          dartType: 'double',
        ),
        _isp.ColumnDefinition(
          name: 'lon',
          columnType: _isp.ColumnType.doublePrecision,
          isNullable: false,
          dartType: 'double',
        ),
        _isp.ColumnDefinition(
          name: 'available',
          columnType: _isp.ColumnType.boolean,
          isNullable: false,
          dartType: 'bool',
        ),
        _isp.ColumnDefinition(
          name: 'imageUrl',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'videoUrl',
          columnType: _isp.ColumnType.text,
          isNullable: true,
          dartType: 'String?',
        ),
        _isp.ColumnDefinition(
          name: 'updatedAt',
          columnType: _isp.ColumnType.timestampWithoutTimeZone,
          isNullable: false,
          dartType: 'DateTime',
        ),
      ],
      foreignKeys: [],
      indexes: [
        _isp.IndexDefinition(
          indexName: 'traffic_camera_camera_id_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'cameraId',
            ),
          ],
          type: 'btree',
          isUnique: true,
          isPrimary: false,
        ),
        _isp.IndexDefinition(
          indexName: 'traffic_camera_lat_lon_idx',
          tableSpace: null,
          elements: [
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lat',
            ),
            _isp.IndexElementDefinition(
              type: _isp.IndexElementDefinitionType.column,
              definition: 'lon',
            ),
          ],
          type: 'btree',
          isUnique: false,
          isPrimary: false,
        ),
      ],
      managed: true,
    ),
  ];

  static String? getClassNameFromObjectJson(dynamic data) =>
      _is.ProtocolDeserialization.readClassName(data);

  @override
  T deserialize<T>(
    dynamic data, [
    Type? t,
  ]) {
    t ??= T;
    final rawDataClassName = _is.ProtocolDeserialization.readClassName(data);
    final dataClassName = rawDataClassName;
    if (dataClassName != null && dataClassName != getClassNameForType(t)) {
      try {
        return deserializeByClassName({
          'className': dataClassName,
          'data': data,
        });
      } on _is.DeserializationClassNameNotFoundException catch (_) {
        // If the className is not recognized (e.g., older client receiving
        // data with a new subtype), fall back to deserializing without the
        // className, using the expected type T.
      }
    }

    if (t == _i7jyhp0n.ArrivalsUnavailableException) {
      return _i7jyhp0n.ArrivalsUnavailableException.fromJson(data) as T;
    }
    if (t == _iwdtqhhy.BusJourney) {
      return _iwdtqhhy.BusJourney.fromJson(data) as T;
    }
    if (t == _i6h7xqb4.NearbyArrivals) {
      return _i6h7xqb4.NearbyArrivals.fromJson(data) as T;
    }
    if (t == _iirlq9cr.StopArrival) {
      return _iirlq9cr.StopArrival.fromJson(data) as T;
    }
    if (t == _i9ovxn8d.StopArrivals) {
      return _i9ovxn8d.StopArrivals.fromJson(data) as T;
    }
    if (t == _inyxtwot.UpcomingCall) {
      return _inyxtwot.UpcomingCall.fromJson(data) as T;
    }
    if (t == _iwawncm9.CameraList) {
      return _iwawncm9.CameraList.fromJson(data) as T;
    }
    if (t == _i3dvc0i3.RouteCamera) {
      return _i3dvc0i3.RouteCamera.fromJson(data) as T;
    }
    if (t == _ird23y2p.RouteCameras) {
      return _ird23y2p.RouteCameras.fromJson(data) as T;
    }
    if (t == _iurzo3ed.TrafficCamera) {
      return _iurzo3ed.TrafficCamera.fromJson(data) as T;
    }
    if (t == _irgaouay.RateLimitedException) {
      return _irgaouay.RateLimitedException.fromJson(data) as T;
    }
    if (t == _ib6pfjtz.LineDisruption) {
      return _ib6pfjtz.LineDisruption.fromJson(data) as T;
    }
    if (t == _i5k1sh9z.LineStatuses) {
      return _i5k1sh9z.LineStatuses.fromJson(data) as T;
    }
    if (t == _iyhghvh7.LivePollerLease) {
      return _iyhghvh7.LivePollerLease.fromJson(data) as T;
    }
    if (t == _ifcsa3b4.LiveSnapshot) {
      return _ifcsa3b4.LiveSnapshot.fromJson(data) as T;
    }
    if (t == _icnvzn87.LiveSubscription) {
      return _icnvzn87.LiveSubscription.fromJson(data) as T;
    }
    if (t == _ihzfx5rn.LiveUpdate) {
      return _ihzfx5rn.LiveUpdate.fromJson(data) as T;
    }
    if (t == _i558ehkx.LiveVehicle) {
      return _i558ehkx.LiveVehicle.fromJson(data) as T;
    }
    if (t == _i8tgrr7g.LiveVehicleFlag) {
      return _i8tgrr7g.LiveVehicleFlag.fromJson(data) as T;
    }
    if (t == _ipcoex3h.TooManyStreamsException) {
      return _ipcoex3h.TooManyStreamsException.fromJson(data) as T;
    }
    if (t == _ipfk4w19.BusLine) {
      return _ipfk4w19.BusLine.fromJson(data) as T;
    }
    if (t == _i2dxnout.BusStop) {
      return _i2dxnout.BusStop.fromJson(data) as T;
    }
    if (t == _iwnppmpa.InvalidBoundsException) {
      return _iwnppmpa.InvalidBoundsException.fromJson(data) as T;
    }
    if (t == _i425sv4u.RouteDirection) {
      return _i425sv4u.RouteDirection.fromJson(data) as T;
    }
    if (t == _i41f15ws.RouteShape) {
      return _i41f15ws.RouteShape.fromJson(data) as T;
    }
    if (t == _imxme98c.RouteStops) {
      return _imxme98c.RouteStops.fromJson(data) as T;
    }
    if (t == _ifaiqgc4.StopDetail) {
      return _ifaiqgc4.StopDetail.fromJson(data) as T;
    }
    if (t == _i3k7zt88.StopLine) {
      return _i3k7zt88.StopLine.fromJson(data) as T;
    }
    if (t == _ism1xpku.StopSummary) {
      return _ism1xpku.StopSummary.fromJson(data) as T;
    }
    if (t == _iycjgh7m.StopsInBounds) {
      return _iycjgh7m.StopsInBounds.fromJson(data) as T;
    }
    if (t == _i1aicigu.SearchResults) {
      return _i1aicigu.SearchResults.fromJson(data) as T;
    }
    if (t == _ixkulw1u.ServerStatus) {
      return _ixkulw1u.ServerStatus.fromJson(data) as T;
    }
    if (t == _is.getType<_i7jyhp0n.ArrivalsUnavailableException?>()) {
      return (data != null
              ? _i7jyhp0n.ArrivalsUnavailableException.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_iwdtqhhy.BusJourney?>()) {
      return (data != null ? _iwdtqhhy.BusJourney.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i6h7xqb4.NearbyArrivals?>()) {
      return (data != null ? _i6h7xqb4.NearbyArrivals.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_iirlq9cr.StopArrival?>()) {
      return (data != null ? _iirlq9cr.StopArrival.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i9ovxn8d.StopArrivals?>()) {
      return (data != null ? _i9ovxn8d.StopArrivals.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_inyxtwot.UpcomingCall?>()) {
      return (data != null ? _inyxtwot.UpcomingCall.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iwawncm9.CameraList?>()) {
      return (data != null ? _iwawncm9.CameraList.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i3dvc0i3.RouteCamera?>()) {
      return (data != null ? _i3dvc0i3.RouteCamera.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ird23y2p.RouteCameras?>()) {
      return (data != null ? _ird23y2p.RouteCameras.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iurzo3ed.TrafficCamera?>()) {
      return (data != null ? _iurzo3ed.TrafficCamera.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_irgaouay.RateLimitedException?>()) {
      return (data != null
              ? _irgaouay.RateLimitedException.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_ib6pfjtz.LineDisruption?>()) {
      return (data != null ? _ib6pfjtz.LineDisruption.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i5k1sh9z.LineStatuses?>()) {
      return (data != null ? _i5k1sh9z.LineStatuses.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iyhghvh7.LivePollerLease?>()) {
      return (data != null ? _iyhghvh7.LivePollerLease.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ifcsa3b4.LiveSnapshot?>()) {
      return (data != null ? _ifcsa3b4.LiveSnapshot.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_icnvzn87.LiveSubscription?>()) {
      return (data != null ? _icnvzn87.LiveSubscription.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ihzfx5rn.LiveUpdate?>()) {
      return (data != null ? _ihzfx5rn.LiveUpdate.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i558ehkx.LiveVehicle?>()) {
      return (data != null ? _i558ehkx.LiveVehicle.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i8tgrr7g.LiveVehicleFlag?>()) {
      return (data != null ? _i8tgrr7g.LiveVehicleFlag.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ipcoex3h.TooManyStreamsException?>()) {
      return (data != null
              ? _ipcoex3h.TooManyStreamsException.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_ipfk4w19.BusLine?>()) {
      return (data != null ? _ipfk4w19.BusLine.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i2dxnout.BusStop?>()) {
      return (data != null ? _i2dxnout.BusStop.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iwnppmpa.InvalidBoundsException?>()) {
      return (data != null
              ? _iwnppmpa.InvalidBoundsException.fromJson(data)
              : null)
          as T;
    }
    if (t == _is.getType<_i425sv4u.RouteDirection?>()) {
      return (data != null ? _i425sv4u.RouteDirection.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i41f15ws.RouteShape?>()) {
      return (data != null ? _i41f15ws.RouteShape.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_imxme98c.RouteStops?>()) {
      return (data != null ? _imxme98c.RouteStops.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ifaiqgc4.StopDetail?>()) {
      return (data != null ? _ifaiqgc4.StopDetail.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_i3k7zt88.StopLine?>()) {
      return (data != null ? _i3k7zt88.StopLine.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_ism1xpku.StopSummary?>()) {
      return (data != null ? _ism1xpku.StopSummary.fromJson(data) : null) as T;
    }
    if (t == _is.getType<_iycjgh7m.StopsInBounds?>()) {
      return (data != null ? _iycjgh7m.StopsInBounds.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_i1aicigu.SearchResults?>()) {
      return (data != null ? _i1aicigu.SearchResults.fromJson(data) : null)
          as T;
    }
    if (t == _is.getType<_ixkulw1u.ServerStatus?>()) {
      return (data != null ? _ixkulw1u.ServerStatus.fromJson(data) : null) as T;
    }
    if (t == List<_inyxtwot.UpcomingCall>) {
      return (data as List)
              .map((e) => deserialize<_inyxtwot.UpcomingCall>(e))
              .toList()
          as T;
    }
    if (t == List<_i9ovxn8d.StopArrivals?>) {
      return (data as List)
              .map((e) => deserialize<_i9ovxn8d.StopArrivals?>(e))
              .toList()
          as T;
    }
    if (t == List<_iirlq9cr.StopArrival>) {
      return (data as List)
              .map((e) => deserialize<_iirlq9cr.StopArrival>(e))
              .toList()
          as T;
    }
    if (t == List<_iurzo3ed.TrafficCamera>) {
      return (data as List)
              .map((e) => deserialize<_iurzo3ed.TrafficCamera>(e))
              .toList()
          as T;
    }
    if (t == List<_i3dvc0i3.RouteCamera>) {
      return (data as List)
              .map((e) => deserialize<_i3dvc0i3.RouteCamera>(e))
              .toList()
          as T;
    }
    if (t == List<_ib6pfjtz.LineDisruption>) {
      return (data as List)
              .map((e) => deserialize<_ib6pfjtz.LineDisruption>(e))
              .toList()
          as T;
    }
    if (t == List<_i558ehkx.LiveVehicle>) {
      return (data as List)
              .map((e) => deserialize<_i558ehkx.LiveVehicle>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == _is.getType<List<String>?>()) {
      return (data != null
              ? (data as List).map((e) => deserialize<String>(e)).toList()
              : null)
          as T;
    }
    if (t == List<_i8tgrr7g.LiveVehicleFlag>) {
      return (data as List)
              .map((e) => deserialize<_i8tgrr7g.LiveVehicleFlag>(e))
              .toList()
          as T;
    }
    if (t == List<double>) {
      return (data as List).map((e) => deserialize<double>(e)).toList() as T;
    }
    if (t == List<_i2dxnout.BusStop>) {
      return (data as List)
              .map((e) => deserialize<_i2dxnout.BusStop>(e))
              .toList()
          as T;
    }
    if (t == List<double?>) {
      return (data as List).map((e) => deserialize<double?>(e)).toList() as T;
    }
    if (t == List<_i3k7zt88.StopLine>) {
      return (data as List)
              .map((e) => deserialize<_i3k7zt88.StopLine>(e))
              .toList()
          as T;
    }
    if (t == List<_ipfk4w19.BusLine>) {
      return (data as List)
              .map((e) => deserialize<_ipfk4w19.BusLine>(e))
              .toList()
          as T;
    }
    if (t == List<_ism1xpku.StopSummary>) {
      return (data as List)
              .map((e) => deserialize<_ism1xpku.StopSummary>(e))
              .toList()
          as T;
    }
    if (t == List<String>) {
      return (data as List).map((e) => deserialize<String>(e)).toList() as T;
    }
    if (t == List<_inx8v3xs.BusLine>) {
      return (data as List)
              .map((e) => deserialize<_inx8v3xs.BusLine>(e))
              .toList()
          as T;
    }
    if (t == List<_i72zeeic.StopSummary>) {
      return (data as List)
              .map((e) => deserialize<_i72zeeic.StopSummary>(e))
              .toList()
          as T;
    }
    final modules = deserializationMetadata.modulesForDeserialization(
      t,
      className: rawDataClassName,
    );
    for (final module in modules) {
      try {
        return module.deserialize<T>(data, t);
      } on _is.DeserializationTypeNotFoundException catch (_) {}
    }

    return super.deserialize<T>(data, t);
  }

  static String? getClassNameForType(Type type) {
    return switch (type) {
      _i7jyhp0n.ArrivalsUnavailableException => 'ArrivalsUnavailableException',
      _iwdtqhhy.BusJourney => 'BusJourney',
      _i6h7xqb4.NearbyArrivals => 'NearbyArrivals',
      _iirlq9cr.StopArrival => 'StopArrival',
      _i9ovxn8d.StopArrivals => 'StopArrivals',
      _inyxtwot.UpcomingCall => 'UpcomingCall',
      _iwawncm9.CameraList => 'CameraList',
      _i3dvc0i3.RouteCamera => 'RouteCamera',
      _ird23y2p.RouteCameras => 'RouteCameras',
      _iurzo3ed.TrafficCamera => 'TrafficCamera',
      _irgaouay.RateLimitedException => 'RateLimitedException',
      _ib6pfjtz.LineDisruption => 'LineDisruption',
      _i5k1sh9z.LineStatuses => 'LineStatuses',
      _iyhghvh7.LivePollerLease => 'LivePollerLease',
      _ifcsa3b4.LiveSnapshot => 'LiveSnapshot',
      _icnvzn87.LiveSubscription => 'LiveSubscription',
      _ihzfx5rn.LiveUpdate => 'LiveUpdate',
      _i558ehkx.LiveVehicle => 'LiveVehicle',
      _i8tgrr7g.LiveVehicleFlag => 'LiveVehicleFlag',
      _ipcoex3h.TooManyStreamsException => 'TooManyStreamsException',
      _ipfk4w19.BusLine => 'BusLine',
      _i2dxnout.BusStop => 'BusStop',
      _iwnppmpa.InvalidBoundsException => 'InvalidBoundsException',
      _i425sv4u.RouteDirection => 'RouteDirection',
      _i41f15ws.RouteShape => 'RouteShape',
      _imxme98c.RouteStops => 'RouteStops',
      _ifaiqgc4.StopDetail => 'StopDetail',
      _i3k7zt88.StopLine => 'StopLine',
      _ism1xpku.StopSummary => 'StopSummary',
      _iycjgh7m.StopsInBounds => 'StopsInBounds',
      _i1aicigu.SearchResults => 'SearchResults',
      _ixkulw1u.ServerStatus => 'ServerStatus',
      _ => null,
    };
  }

  @override
  String? getClassNameForObject(Object? data) {
    String? className = super.getClassNameForObject(data);
    if (className != null) return className;

    if (data is Map<String, dynamic> && data['__className__'] is String) {
      return (data['__className__'] as String).replaceFirst('bustracker.', '');
    }

    switch (data) {
      case _i7jyhp0n.ArrivalsUnavailableException():
        return 'ArrivalsUnavailableException';
      case _iwdtqhhy.BusJourney():
        return 'BusJourney';
      case _i6h7xqb4.NearbyArrivals():
        return 'NearbyArrivals';
      case _iirlq9cr.StopArrival():
        return 'StopArrival';
      case _i9ovxn8d.StopArrivals():
        return 'StopArrivals';
      case _inyxtwot.UpcomingCall():
        return 'UpcomingCall';
      case _iwawncm9.CameraList():
        return 'CameraList';
      case _i3dvc0i3.RouteCamera():
        return 'RouteCamera';
      case _ird23y2p.RouteCameras():
        return 'RouteCameras';
      case _iurzo3ed.TrafficCamera():
        return 'TrafficCamera';
      case _irgaouay.RateLimitedException():
        return 'RateLimitedException';
      case _ib6pfjtz.LineDisruption():
        return 'LineDisruption';
      case _i5k1sh9z.LineStatuses():
        return 'LineStatuses';
      case _iyhghvh7.LivePollerLease():
        return 'LivePollerLease';
      case _ifcsa3b4.LiveSnapshot():
        return 'LiveSnapshot';
      case _icnvzn87.LiveSubscription():
        return 'LiveSubscription';
      case _ihzfx5rn.LiveUpdate():
        return 'LiveUpdate';
      case _i558ehkx.LiveVehicle():
        return 'LiveVehicle';
      case _i8tgrr7g.LiveVehicleFlag():
        return 'LiveVehicleFlag';
      case _ipcoex3h.TooManyStreamsException():
        return 'TooManyStreamsException';
      case _ipfk4w19.BusLine():
        return 'BusLine';
      case _i2dxnout.BusStop():
        return 'BusStop';
      case _iwnppmpa.InvalidBoundsException():
        return 'InvalidBoundsException';
      case _i425sv4u.RouteDirection():
        return 'RouteDirection';
      case _i41f15ws.RouteShape():
        return 'RouteShape';
      case _imxme98c.RouteStops():
        return 'RouteStops';
      case _ifaiqgc4.StopDetail():
        return 'StopDetail';
      case _i3k7zt88.StopLine():
        return 'StopLine';
      case _ism1xpku.StopSummary():
        return 'StopSummary';
      case _iycjgh7m.StopsInBounds():
        return 'StopsInBounds';
      case _i1aicigu.SearchResults():
        return 'SearchResults';
      case _ixkulw1u.ServerStatus():
        return 'ServerStatus';
    }
    className = _isp.Protocol().getClassNameForObject(data);
    if (className != null) {
      return className.contains('.') ? className : 'serverpod.$className';
    }
    return null;
  }

  @override
  dynamic deserializeByClassName(Map<String, dynamic> data) {
    var dataClassName = data['className'];
    if (dataClassName is! String) {
      return super.deserializeByClassName(data);
    }
    if (dataClassName == 'ArrivalsUnavailableException') {
      return deserialize<_i7jyhp0n.ArrivalsUnavailableException>(data['data']);
    }
    if (dataClassName == 'BusJourney') {
      return deserialize<_iwdtqhhy.BusJourney>(data['data']);
    }
    if (dataClassName == 'NearbyArrivals') {
      return deserialize<_i6h7xqb4.NearbyArrivals>(data['data']);
    }
    if (dataClassName == 'StopArrival') {
      return deserialize<_iirlq9cr.StopArrival>(data['data']);
    }
    if (dataClassName == 'StopArrivals') {
      return deserialize<_i9ovxn8d.StopArrivals>(data['data']);
    }
    if (dataClassName == 'UpcomingCall') {
      return deserialize<_inyxtwot.UpcomingCall>(data['data']);
    }
    if (dataClassName == 'CameraList') {
      return deserialize<_iwawncm9.CameraList>(data['data']);
    }
    if (dataClassName == 'RouteCamera') {
      return deserialize<_i3dvc0i3.RouteCamera>(data['data']);
    }
    if (dataClassName == 'RouteCameras') {
      return deserialize<_ird23y2p.RouteCameras>(data['data']);
    }
    if (dataClassName == 'TrafficCamera') {
      return deserialize<_iurzo3ed.TrafficCamera>(data['data']);
    }
    if (dataClassName == 'RateLimitedException') {
      return deserialize<_irgaouay.RateLimitedException>(data['data']);
    }
    if (dataClassName == 'LineDisruption') {
      return deserialize<_ib6pfjtz.LineDisruption>(data['data']);
    }
    if (dataClassName == 'LineStatuses') {
      return deserialize<_i5k1sh9z.LineStatuses>(data['data']);
    }
    if (dataClassName == 'LivePollerLease') {
      return deserialize<_iyhghvh7.LivePollerLease>(data['data']);
    }
    if (dataClassName == 'LiveSnapshot') {
      return deserialize<_ifcsa3b4.LiveSnapshot>(data['data']);
    }
    if (dataClassName == 'LiveSubscription') {
      return deserialize<_icnvzn87.LiveSubscription>(data['data']);
    }
    if (dataClassName == 'LiveUpdate') {
      return deserialize<_ihzfx5rn.LiveUpdate>(data['data']);
    }
    if (dataClassName == 'LiveVehicle') {
      return deserialize<_i558ehkx.LiveVehicle>(data['data']);
    }
    if (dataClassName == 'LiveVehicleFlag') {
      return deserialize<_i8tgrr7g.LiveVehicleFlag>(data['data']);
    }
    if (dataClassName == 'TooManyStreamsException') {
      return deserialize<_ipcoex3h.TooManyStreamsException>(data['data']);
    }
    if (dataClassName == 'BusLine') {
      return deserialize<_ipfk4w19.BusLine>(data['data']);
    }
    if (dataClassName == 'BusStop') {
      return deserialize<_i2dxnout.BusStop>(data['data']);
    }
    if (dataClassName == 'InvalidBoundsException') {
      return deserialize<_iwnppmpa.InvalidBoundsException>(data['data']);
    }
    if (dataClassName == 'RouteDirection') {
      return deserialize<_i425sv4u.RouteDirection>(data['data']);
    }
    if (dataClassName == 'RouteShape') {
      return deserialize<_i41f15ws.RouteShape>(data['data']);
    }
    if (dataClassName == 'RouteStops') {
      return deserialize<_imxme98c.RouteStops>(data['data']);
    }
    if (dataClassName == 'StopDetail') {
      return deserialize<_ifaiqgc4.StopDetail>(data['data']);
    }
    if (dataClassName == 'StopLine') {
      return deserialize<_i3k7zt88.StopLine>(data['data']);
    }
    if (dataClassName == 'StopSummary') {
      return deserialize<_ism1xpku.StopSummary>(data['data']);
    }
    if (dataClassName == 'StopsInBounds') {
      return deserialize<_iycjgh7m.StopsInBounds>(data['data']);
    }
    if (dataClassName == 'SearchResults') {
      return deserialize<_i1aicigu.SearchResults>(data['data']);
    }
    if (dataClassName == 'ServerStatus') {
      return deserialize<_ixkulw1u.ServerStatus>(data['data']);
    }
    if (dataClassName.startsWith('serverpod.')) {
      return _isp.Protocol().deserializeByClassName({
        ...data,
        'className': dataClassName.substring(10),
      });
    }
    return super.deserializeByClassName(data);
  }

  @override
  _is.Table? getTableForType(Type t) {
    {
      var table = _isp.Protocol().getTableForType(t);
      if (table != null) {
        return table;
      }
    }
    switch (t) {
      case _iurzo3ed.TrafficCamera:
        return _iurzo3ed.TrafficCamera.t;
      case _iyhghvh7.LivePollerLease:
        return _iyhghvh7.LivePollerLease.t;
      case _ipfk4w19.BusLine:
        return _ipfk4w19.BusLine.t;
      case _i2dxnout.BusStop:
        return _i2dxnout.BusStop.t;
      case _i41f15ws.RouteShape:
        return _i41f15ws.RouteShape.t;
    }
    return null;
  }

  @override
  List<_isp.TableDefinition> getTargetTableDefinitions() =>
      targetTableDefinitions;

  @override
  List<_isp.TableDefinition> getOwnTableDefinitions() => _ownTableDefinitions;

  @override
  String getModuleName() => 'bustracker';

  /// Maps any `Record`s known to this [Protocol] to their JSON representation
  ///
  /// Throws in case the record type is not known.
  ///
  /// This method will return `null` (only) for `null` inputs.
  Map<String, dynamic>? mapRecordToJson(Record? record) {
    if (record == null) {
      return null;
    }
    try {
      return _isp.Protocol().mapRecordToJson(record);
    } catch (_) {}
    throw Exception('Unsupported record type ${record.runtimeType}');
  }
}
