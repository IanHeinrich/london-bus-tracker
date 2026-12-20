import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Whether the page is on screen, by the document's `visibilityState`.
bool pageVisible() => web.document.visibilityState == 'visible';

/// Calls [onChange] on the document's `visibilitychange` and the window's
/// `pageshow`, which a restore from the back-forward cache fires; returns
/// what stops it.
void Function() watchPage(void Function() onChange) {
  final listener = ((web.Event _) => onChange()).toJS;
  web.document.addEventListener('visibilitychange', listener);
  web.window.addEventListener('pageshow', listener);
  return () {
    web.document.removeEventListener('visibilitychange', listener);
    web.window.removeEventListener('pageshow', listener);
  };
}
