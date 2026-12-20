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
import 'package:serverpod_client/serverpod_client.dart' as _isc;

/// Something worth telling a rider about one bus, beyond where it is.
///
/// Bunching is not one: the app works it out from the buses it has.
enum LiveVehicleFlag implements _isc.SerializableModel {
  /// The latest fix is more than 90 s old.
  stale,

  /// The latest fix is more than 60 m from the route line, or the line has
  /// no stored shape.
  offRoute,

  /// The trip ends at a stop ahead, at least two stops before the end of
  /// the route and not where a timetabled short route ends. The stop's
  /// name is `LiveVehicle.endsAt`.
  endsEarly,

  /// At least 3 fixes spanning 2 min or more, all within 15 m of each other,
  /// away from a stop and either end of the route. Clears on the first fix
  /// more than 25 m away. When it began is `LiveVehicle.stuckSince`.
  stuck,
  ;

  static LiveVehicleFlag fromJson(String name) {
    switch (name) {
      case 'stale':
        return LiveVehicleFlag.stale;
      case 'offRoute':
        return LiveVehicleFlag.offRoute;
      case 'endsEarly':
        return LiveVehicleFlag.endsEarly;
      case 'stuck':
        return LiveVehicleFlag.stuck;
      default:
        throw ArgumentError(
          'Value "$name" cannot be converted to "LiveVehicleFlag"',
        );
    }
  }

  @override
  String toJson() => name;

  @override
  String toString() => name;
}
