import 'package:flutter/foundation.dart';

/// What a mouse pointer is over: a bus, a stop or a traffic camera.
@immutable
sealed class Hovered {
  const Hovered();
}

/// The bus [plate].
final class HoveredBus extends Hovered {
  const HoveredBus(this.plate);

  final String plate;

  @override
  bool operator ==(Object other) => other is HoveredBus && other.plate == plate;

  @override
  int get hashCode => plate.hashCode;
}

/// The stop [naptanId].
final class HoveredStop extends Hovered {
  const HoveredStop(this.naptanId);

  final String naptanId;

  @override
  bool operator ==(Object other) =>
      other is HoveredStop && other.naptanId == naptanId;

  @override
  int get hashCode => naptanId.hashCode;
}

/// The traffic camera [cameraId].
final class HoveredCamera extends Hovered {
  const HoveredCamera(this.cameraId);

  final String cameraId;

  @override
  bool operator ==(Object other) =>
      other is HoveredCamera && other.cameraId == cameraId;

  @override
  int get hashCode => cameraId.hashCode;
}
