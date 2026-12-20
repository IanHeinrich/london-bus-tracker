import 'package:flutter/foundation.dart';

/// Tells a painter to paint again without rebuilding anything.
class RepaintNotifier extends ChangeNotifier {
  void repaint() => notifyListeners();
}
