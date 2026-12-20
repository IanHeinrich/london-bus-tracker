import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/update_service.dart';
import 'package:flutter/material.dart';

/// Offers a new release as a banner over whatever screen is showing, once
/// per version ([UpdateService.available]), until the rider reloads or
/// puts it off. Wraps every screen, under the app's scaffold messenger, and
/// runs the [UpdateService] checks while the app is up.
class UpdateNotice extends StatefulWidget {
  const UpdateNotice({super.key, required this.child});

  final Widget child;

  /// What the rider is told, and the buttons.
  static const text = 'A new version is ready';
  static const reloadText = 'Reload';
  static const laterText = 'Later';

  @override
  State<UpdateNotice> createState() => _UpdateNoticeState();
}

class _UpdateNoticeState extends State<UpdateNotice> {
  final _updates = locator<UpdateService>();
  String? _shown;

  @override
  void initState() {
    super.initState();
    _updates
      ..addListener(_onChanged)
      ..start();
  }

  void _onChanged() {
    final version = _updates.available;
    if (!mounted || version == null || version == _shown) return;
    _shown = version;
    ScaffoldMessenger.maybeOf(context)?.showMaterialBanner(
      MaterialBanner(
        content: const Text(UpdateNotice.text),
        actions: [
          TextButton(
            onPressed: _later,
            child: const Text(UpdateNotice.laterText),
          ),
          TextButton(
            onPressed: _updates.reload,
            child: const Text(UpdateNotice.reloadText),
          ),
        ],
      ),
    );
  }

  void _later() {
    ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    _updates.dismiss();
  }

  @override
  void dispose() {
    _updates
      ..removeListener(_onChanged)
      ..stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
