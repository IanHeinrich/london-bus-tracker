/// One of the eight ways a traffic camera can face, read from TfL's free
/// text, with its compass bearing in degrees.
enum CameraFacing {
  /// Looks north.
  north(0, 'north'),

  /// Looks north east.
  northEast(45, 'north east'),

  /// Looks east.
  east(90, 'east'),

  /// Looks south east.
  southEast(135, 'south east'),

  /// Looks south.
  south(180, 'south'),

  /// Looks south west.
  southWest(225, 'south west'),

  /// Looks west.
  west(270, 'west'),

  /// Looks north west.
  northWest(315, 'north west');

  const CameraFacing(this.bearing, this.words);

  /// Clockwise from north.
  final double bearing;

  /// How the app says it: "north east".
  final String words;

  /// "Faces north east".
  String get label => 'Faces $words';

  static CameraFacing? _of(String northSouth, String eastWest) {
    final ns = northSouth.isEmpty ? '' : northSouth[0];
    final ew = eastWest.isEmpty ? '' : eastWest[0];
    return switch ((ns, ew)) {
      ('n', '') => north,
      ('s', '') => south,
      ('', 'e') => east,
      ('', 'w') => west,
      ('n', 'e') => northEast,
      ('n', 'w') => northWest,
      ('s', 'e') => southEast,
      ('s', 'w') => southWest,
      _ => null,
    };
  }

  /// The facing of one compass word or letter: "north", "e".
  static CameraFacing? _ofSingle(String word) =>
      word.startsWith('n') || word.startsWith('s')
      ? _of(word, '')
      : _of('', word);
}

/// What a camera's `view` text says, tidied: the way it faces, when the
/// text names one, and what else it says ("A10 towards Shoreditch"), when
/// anything is left.
typedef CameraView = ({CameraFacing? facing, String? detail});

/// The first compass word or abbreviation in a view text, in eight
/// directions: "north east", "NE", "N/WEST", "N/B" (northbound),
/// "Southbound", "east". The alternatives are tried longest first at each
/// place, so "north east" is not read as "north".
final _compass = RegExp(
  // north east, north-east, northeast, north/east
  r'\b(?<ns1>north|south)[\s\-/]*(?<ew1>east|west)(?:\s*bound)?\b'
  // N/EAST, S/W, N\/WEST
  r'|\b(?<ns2>n|s)\s*/\s*(?<ew2>east|west|e|w)\b'
  // north, south, east, west, and their -bound
  r'|\b(?<word>north|south|east|west)(?:\s*bound)?\b'
  // N/B, E/B: northbound, eastbound
  r'|\b(?<slashBound>n|s|e|w)\s*/\s*b\b'
  // NE, NW, SE, SW
  r'|\b(?<ns3>n|s)(?<ew3>e|w)\b'
  // NB, SB, EB, WB
  r'|\b(?<bound>n|s|e|w)b\b',
  caseSensitive: false,
);

/// The facing a [_compass] match names: a pair of north-or-south and
/// east-or-west groups, or one group naming a single direction.
CameraFacing? _facingOf(RegExpMatch match) {
  String? group(String name) => match.namedGroup(name)?.toLowerCase();
  for (final (ns, ew) in const [
    ('ns1', 'ew1'),
    ('ns2', 'ew2'),
    ('ns3', 'ew3'),
  ]) {
    final northSouth = group(ns);
    if (northSouth != null) return CameraFacing._of(northSouth, group(ew)!);
  }
  final single = group('word') ?? group('slashBound') ?? group('bound');
  return single == null ? null : CameraFacing._ofSingle(single);
}

/// Words that say nothing once the facing is read: "facing", "(Home)",
/// "Home", "Zoom", "view" and the like.
final _filler = RegExp(
  r'\(\s*home\s*\)|\bfacing\b|\bhome\b|\bzoom(?:ed)?\b|\bview\b',
  caseSensitive: false,
);

/// Reads [view], TfL's free text for which way a camera looks ("East
/// Facing (Home)", "SOUTH-A10 twds Shoreditch", "N\/WEST-A2 Old Kent Rd",
/// "Zoom west - Deptford Bridge", "Home"): the first compass word or
/// abbreviation is the facing; the rest, tidied ([tidyCameraText]), with
/// "(Home)", "Home", "Zoom" and "Facing" dropped, is the detail. "Home"
/// alone, "Zoom" alone or a place name alone has no facing.
CameraView readCameraView(String? view) {
  if (view == null) return (facing: null, detail: null);
  final text = view.replaceAll(r'\/', '/');
  final match = _compass.firstMatch(text);
  CameraFacing? facing;
  var rest = text;
  if (match != null) {
    facing = _facingOf(match);
    rest = text.replaceRange(match.start, match.end, ' ');
  }
  final detail = tidyCameraText(rest.replaceAll(_filler, ' '));
  return (facing: facing, detail: detail.isEmpty ? null : detail);
}

/// Words left in capitals: they are names, not shouting.
const _keepCapitals = {'UK', 'DLR', 'TFL', 'BBC', 'NCP', 'LU'};

/// TfL's abbreviations, as whole words in any case, and what they stand
/// for.
final _abbreviations = <(RegExp, String)>[
  for (final (pattern, words) in [
    (r'\bcxr\b\.?', 'Charing Cross Rd'),
    (r'\b(?:embkmt|emb)\b\.?', 'Embankment'),
    (r'\bjct\b\.?', 'junction'),
    (r'\bbuck\b\.?(?=\s+palace\b)', 'Buckingham'),
    (r'\brbt\b\.?', 'roundabout'),
    (r'\bstn\b\.?', 'Station'),
    (r'\bpk\b\.?', 'Park'),
    (r'\bgdns\b\.?', 'Gardens'),
    (r'\bopp\b\.?', 'opposite'),
    (r'\bped\.?\s*x\b\.?', 'pedestrian crossing'),
  ])
    (RegExp(pattern, caseSensitive: false), words),
];

/// [text] as the app shows it: `\/` as `/`, "twds" as "towards", words in
/// capitals ("OLD KENT RD") in ordinary case ("Old Kent Rd"), but not road
/// numbers such as A10, TfL's abbreviations spelt out ("CXR" as "Charing
/// Cross Rd", "Stn" as "Station", "Ped X" as "pedestrian crossing"), a
/// slash spaced, separators and spaces at the ends dropped, and runs of
/// spaces made one.
String tidyCameraText(String text) {
  var tidy = text
      .replaceAll(r'\/', '/')
      .replaceAll(_towards, 'towards')
      .replaceAll(_slash, ' / ')
      .replaceAll(_spaces, ' ');
  tidy = tidy.replaceAllMapped(_word, (match) {
    final word = match.group(0)!;
    if (word.length < 2 ||
        word != word.toUpperCase() ||
        _keepCapitals.contains(word)) {
      return word;
    }
    return word[0] + word.substring(1).toLowerCase();
  });
  for (final (pattern, words) in _abbreviations) {
    tidy = tidy.replaceAll(pattern, words);
  }
  return tidy
      .replaceAll(_endSeparators, '')
      .replaceAll(_doubleDash, ' - ')
      .trim();
}

final _towards = RegExp(
  r'\b(?:twds|twd|towds|tow|twrds)\b\.?',
  caseSensitive: false,
);
final _slash = RegExp(r'\s*/\s*');
final _spaces = RegExp(r'\s+');
final _word = RegExp(r"\b[A-Za-z][A-Za-z']*\b");

/// Separators left at either end once the facing and filler are out. A
/// full stop goes only from the start: at the end it closes an
/// abbreviation, as in "Old Kent Rd.".
final _endSeparators = RegExp(r'^[\s\-–:,;/.]+|[\s\-–:,;/]+$');

/// Two dashes left where the facing stood between them, as in
/// "A2 - North - Deptford", which become one.
final _doubleDash = RegExp(r'\s+-\s+-\s+');
