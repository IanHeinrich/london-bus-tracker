/// "Stuck for 4 min", for a bus still for [age].
String stuckForText(Duration age) => 'Stuck for ${_minutes(age)} min';

/// "Not moving for 4 min": [stuckForText] for a stop's row, where a bus is
/// not called stuck.
String notMovingText(Duration age) => 'Not moving for ${_minutes(age)} min';

/// The whole minutes in [age], at least one: a bus flagged stuck has been
/// still for a while already, so "0 min" would read as not stuck.
int _minutes(Duration age) => age.inMinutes < 1 ? 1 : age.inMinutes;
