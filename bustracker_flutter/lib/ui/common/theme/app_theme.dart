import 'package:bustracker_flutter/ui/common/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// The colours `ColorScheme` has no slot for: the map's land, the problem
/// amber, the bus markers and a traffic camera's viewfinder.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.ground,
    required this.card,
    required this.border,
    required this.muted,
    required this.accentSoft,
    required this.amber,
    required this.onAmber,
    required this.busMarkers,
    required this.mapLand,
    this.viewfinder = BrandColors.viewfinder,
    this.onViewfinder = BrandColors.onViewfinder,
    this.viewfinderChip = BrandColors.viewfinderChip,
    this.viewfinderMuted = BrandColors.viewfinderMuted,
  });

  /// Daylight or Night; the map style follows it.
  final Brightness brightness;
  final Color ground;
  final Color card;
  final Color border;
  final Color muted;
  final Color accentSoft;

  /// Problems only.
  final Color amber;
  final Color onAmber;

  /// Bus markers in every state.
  final BusMarkerColors busMarkers;

  /// The map style's land colour, shown while there are no tiles.
  final Color mapLand;

  /// A traffic camera's frame, the same in both themes: its dark ground,
  /// the words on it, the chips over the picture and its quiet words.
  final Color viewfinder;
  final Color onViewfinder;
  final Color viewfinderChip;
  final Color viewfinderMuted;

  static const light = AppPalette(
    brightness: Brightness.light,
    ground: LightColors.ground,
    card: LightColors.card,
    border: LightColors.border,
    muted: LightColors.muted,
    accentSoft: LightColors.accentSoft,
    amber: BrandColors.amber,
    onAmber: BrandColors.onAmber,
    busMarkers: BusMarkerColors.light,
    mapLand: LightColors.mapLand,
  );

  static const dark = AppPalette(
    brightness: Brightness.dark,
    ground: DarkColors.ground,
    card: DarkColors.card,
    border: DarkColors.border,
    muted: DarkColors.muted,
    accentSoft: DarkColors.accentSoft,
    amber: BrandColors.amber,
    onAmber: BrandColors.onAmber,
    busMarkers: BusMarkerColors.dark,
    mapLand: DarkColors.mapLand,
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? ground,
    Color? card,
    Color? border,
    Color? muted,
    Color? accentSoft,
    Color? amber,
    Color? onAmber,
    BusMarkerColors? busMarkers,
    Color? mapLand,
    Color? viewfinder,
    Color? onViewfinder,
    Color? viewfinderChip,
    Color? viewfinderMuted,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      ground: ground ?? this.ground,
      card: card ?? this.card,
      border: border ?? this.border,
      muted: muted ?? this.muted,
      accentSoft: accentSoft ?? this.accentSoft,
      amber: amber ?? this.amber,
      onAmber: onAmber ?? this.onAmber,
      busMarkers: busMarkers ?? this.busMarkers,
      mapLand: mapLand ?? this.mapLand,
      viewfinder: viewfinder ?? this.viewfinder,
      onViewfinder: onViewfinder ?? this.onViewfinder,
      viewfinderChip: viewfinderChip ?? this.viewfinderChip,
      viewfinderMuted: viewfinderMuted ?? this.viewfinderMuted,
    );
  }

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      ground: Color.lerp(ground, other.ground, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      onAmber: Color.lerp(onAmber, other.onAmber, t)!,
      busMarkers: t < 0.5 ? busMarkers : other.busMarkers,
      mapLand: Color.lerp(mapLand, other.mapLand, t)!,
      viewfinder: Color.lerp(viewfinder, other.viewfinder, t)!,
      onViewfinder: Color.lerp(onViewfinder, other.onViewfinder, t)!,
      viewfinderChip: Color.lerp(viewfinderChip, other.viewfinderChip, t)!,
      viewfinderMuted: Color.lerp(viewfinderMuted, other.viewfinderMuted, t)!,
    );
  }
}

/// The bus marker colours for one brightness.
///
/// Never blended: marker images are cached per brightness, so a theme
/// animation switches from one set to the other halfway through.
@immutable
class BusMarkerColors {
  const BusMarkerColors({
    required this.brightness,
    required this.badge,
    required this.onBadge,
    required this.casing,
    required this.shadow,
    required this.accent,
    required this.onAccent,
    required this.outlinedFill,
    required this.night,
    required this.onNight,
    required this.amber,
    required this.onAmber,
    required this.ghost,
  });

  final Brightness brightness;

  /// A live bus, and the ends-early tag's outline.
  final Color badge;
  final Color onBadge;

  /// Behind every badge edge and pointer, so markers read over roads,
  /// water, route lines and each other.
  final Color casing;
  final Color shadow;

  /// On the selected route.
  final Color accent;
  final Color onAccent;

  /// Inside the outlined badges: the other direction and unconfirmed.
  final Color outlinedFill;

  /// Night routes while nothing is focused.
  final Color night;
  final Color onNight;

  /// Stuck.
  final Color amber;
  final Color onAmber;

  /// Unconfirmed: the dashed outline and its number.
  final Color ghost;

  static const light = BusMarkerColors(
    brightness: Brightness.light,
    badge: LightColors.busBadge,
    onBadge: LightColors.onBusBadge,
    casing: LightColors.busCasing,
    shadow: LightColors.busShadow,
    accent: LightColors.accent,
    onAccent: Colors.white,
    outlinedFill: LightColors.card,
    night: LightColors.busNight,
    onNight: LightColors.onBusNight,
    amber: BrandColors.amber,
    onAmber: LightColors.busBadge,
    ghost: LightColors.busGhost,
  );

  static const dark = BusMarkerColors(
    brightness: Brightness.dark,
    badge: DarkColors.busBadge,
    onBadge: DarkColors.onBusBadge,
    casing: DarkColors.busCasing,
    shadow: DarkColors.busShadow,
    accent: DarkColors.accent,
    onAccent: DarkColors.onAccent,
    outlinedFill: DarkColors.card,
    night: DarkColors.busNight,
    onNight: DarkColors.onBusNight,
    amber: BrandColors.amber,
    onAmber: LightColors.busBadge,
    ghost: DarkColors.busGhost,
  );
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final palette = isDark ? AppPalette.dark : AppPalette.light;
  final accent = isDark ? DarkColors.accent : LightColors.accent;
  final onAccent = isDark ? DarkColors.onAccent : Colors.white;
  final text = isDark ? DarkColors.text : LightColors.text;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: accent,
    onPrimary: onAccent,
    primaryContainer: palette.accentSoft,
    onPrimaryContainer: accent,
    secondary: accent,
    onSecondary: onAccent,
    error: palette.amber,
    onError: palette.onAmber,
    surface: palette.card,
    onSurface: text,
    onSurfaceVariant: palette.muted,
    surfaceContainerLowest: palette.card,
    surfaceContainerLow: palette.card,
    surfaceContainer: palette.card,
    surfaceContainerHigh: palette.card,
    surfaceContainerHighest: palette.card,
    outline: palette.border,
    outlineVariant: palette.border,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    // Bundled (pubspec fonts), so the web app draws text without fetching a
    // font from Google, and every platform looks the same.
    fontFamily: 'Roboto',
  );

  return base.copyWith(
    scaffoldBackgroundColor: palette.ground,
    extensions: [palette],
  );
}
