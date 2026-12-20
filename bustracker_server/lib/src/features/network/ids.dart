/// [lineId] as the network and the live store key lines: trimmed and in
/// lower case, so ` N73` is `n73`.
String normaliseLineId(String lineId) => lineId.trim().toLowerCase();

/// [naptanId] as the network keys stops: trimmed and in upper case, so
/// ` 490000007f` is `490000007F`.
String normaliseStopId(String naptanId) => naptanId.trim().toUpperCase();
