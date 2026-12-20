/// One of a route's two directions of travel, named as TfL names them.
///
/// BODS `DirectionRef` gives 1 or 2 instead; which is which is per route
/// (on route 73, 1 is outbound), so the caller maps it.
enum RouteDirection {
  /// TfL's "outbound" direction.
  outbound,

  /// TfL's "inbound" direction.
  inbound,
}
