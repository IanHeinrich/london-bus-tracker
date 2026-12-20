/// A map box as `(minLat, minLon, maxLat, maxLon)`.
typedef Box = (double, double, double, double);

/// Route 73's whole length, with a margin.
const Box route73Box = (51.50, -0.15, 51.58, -0.05);

/// Around the Angel, where route 73 runs along Essex Road.
const Box angelBox = (51.525, -0.115, 51.545, -0.09);

const Box croydonBox = (51.36, -0.11, 51.39, -0.08);

/// Boxes refused by everything that takes one, each with what is wrong
/// with it.
const List<(String, Box)> invalidBoxes = [
  ('inverted', (51.6, -0.1, 51.5, 0)),
  ('out of range', (89.95, 0, 90.05, 0.1)),
  ('too large', (51, -1, 52, 1)),
];

/// Refused too, but only a stream can be sent it here: the test tools encode
/// a call's arguments as JSON, which has no NaN.
const Box nanBox = (double.nan, -0.1, 51.5, 0);
