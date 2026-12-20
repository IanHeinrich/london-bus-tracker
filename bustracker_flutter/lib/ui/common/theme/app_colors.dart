import 'package:flutter/material.dart';

/// Raw colour tokens from the brand: the Daylight palette and its Night
/// counterpart. Widgets never use these directly: `buildAppTheme()` puts
/// them on `ColorScheme` and `AppPalette`, and widgets read those.
abstract final class LightColors {
  /// "Yours / selected".
  static const accent = Color(0xFF2347F5);
  static const accentSoft = Color(0xFFE3E8FE);
  static const ground = Color(0xFFF2F0EB);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFD8D3C8);
  static const text = Color(0xFF111111);
  static const muted = Color(0xFF66635C);

  /// The style's land colour, under everything while tiles load.
  static const mapLand = Color(0xFFF2F0EB);

  /// Bus markers: near-black badges in white casing.
  static const busBadge = Color(0xFF1C1F24);
  static const onBusBadge = Color(0xFFFFFFFF);
  static const busCasing = Color(0xFFFFFFFF);

  /// Night routes (N73 …) while nothing is focused: a dark indigo.
  static const busNight = Color(0xFF312E81);
  static const onBusNight = Color(0xFFFFFFFF);
  static const busGhost = Color(0xFF5E5C57);
  static const busShadow = Color(0x4714161A);
}

/// Night counterparts.
abstract final class DarkColors {
  static const accent = Color(0xFF6E8BFF);
  static const onAccent = Color(0xFF0A1440);
  static const accentSoft = Color(0xFF1E2747);
  static const ground = Color(0xFF14171B);
  static const card = Color(0xFF1C2026);
  static const border = Color(0xFF2E353D);
  static const text = Color(0xFFECEEF1);
  static const muted = Color(0xFF8C939C);
  static const mapLand = Color(0xFF14171B);

  /// Bus markers turn light in near-black casing, so they read on the
  /// Night land.
  static const busBadge = Color(0xFFECEEF1);
  static const onBusBadge = Color(0xFF14171B);
  static const busCasing = Color(0xFF0B0D10);

  /// Night routes turn a light indigo, as every Night badge is light.
  static const busNight = Color(0xFFA7A2F2);
  static const onBusNight = Color(0xFF14171B);
  static const busGhost = Color(0xFF8C939C);
  static const busShadow = Color(0x66000000);
}

/// The tones that stay the same in Daylight and Night.
abstract final class BrandColors {
  /// Problems only: stuck, out of date, disruptions.
  static const amber = Color(0xFFF08C00);
  static const onAmber = Color(0xFF111111);

  /// Behind a traffic camera's picture, so letterboxing looks deliberate.
  static const viewfinder = Color(0xFF0B0D10);
  static const onViewfinder = Color(0xFFFFFFFF);

  /// The chips and pills over a camera's picture: the viewfinder, see-through.
  static const viewfinderChip = Color(0xB30B0D10);

  /// Quiet words on the viewfinder: a camera's state.
  static const viewfinderMuted = Color(0xFF8C939C);
}
