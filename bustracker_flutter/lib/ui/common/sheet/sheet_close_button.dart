import 'package:bustracker_flutter/ui/common/sheet/side_panel_column.dart';
import 'package:flutter/material.dart';

/// A focus sheet's X: [onBack] in the second of a wide window's two
/// columns, closing that column, else [onClose].
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({
    super.key,
    required this.onClose,
    required this.onBack,
  });

  final VoidCallback onClose;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Close',
    icon: const Icon(Icons.close),
    onPressed: SidePanelColumn.isSecond(context) ? onBack : onClose,
  );
}
