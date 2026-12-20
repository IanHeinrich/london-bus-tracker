import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:flutter/material.dart';

/// Shows a snack bar saying the server is busy each time it starts turning
/// the app away as over its limit ([ApiService.busy]), over whatever screen
/// is showing. Wraps every screen, under the app's scaffold messenger.
class BusyNotice extends StatefulWidget {
  const BusyNotice({super.key, required this.child});

  final Widget child;

  /// What the rider is told.
  static const text = 'Busy, try again in a moment';

  @override
  State<BusyNotice> createState() => _BusyNoticeState();
}

class _BusyNoticeState extends State<BusyNotice> {
  StreamSubscription<RateLimitedException>? _busy;

  @override
  void initState() {
    super.initState();
    _busy = locator<ApiService>().busy.listen((_) => _show());
  }

  void _show() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(BusyNotice.text)));
  }

  @override
  void dispose() {
    unawaited(_busy?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
