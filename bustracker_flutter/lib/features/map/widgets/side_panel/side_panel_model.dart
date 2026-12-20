import 'dart:async';

import 'package:bustracker_flutter/features/search/views/search/search_viewmodel.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart'
    show FocusNode, GlobalKey, TextEditingController;

/// How far a wide window's side panel covers the map's left side, in
/// pixels: open as [one] column, open as [two] (null without room for
/// them), and [collapsed].
typedef SidePanelCovers = ({double one, double? two, double collapsed});

/// A wide window's side panel: how much of the map it covers, its columns,
/// whether it is collapsed, Nearby's search at its top, and the map
/// screen's keyboard focus. Notifies only for what the panel's own widgets
/// show.
class SidePanelModel extends ChangeNotifier {
  SidePanelModel({
    required MapFocusService focus,
    required VoidCallback togglePanel,
  }) : _focus = focus,
       _togglePanel = togglePanel {
    searchFocus.addListener(_onSearchFocusChanged);
  }

  final MapFocusService _focus;

  /// Collapses or opens the panel, keeping the map's selection in view.
  final VoidCallback _togglePanel;

  final searchField = TextEditingController();
  final searchFocus = FocusNode(debugLabel: 'Panel search');

  /// The map screen's own focus, which takes its keys on a wide window
  /// when nothing in it has focus ([claimKeys]). The search gives focus
  /// back to it when it closes.
  final keysFocus = FocusNode(debugLabel: 'Map keys');

  bool _disposed = false;

  /// How much of the map's left side the panel covers, in pixels: open as
  /// one column, open as two ([twoColumns], or null when the window has no
  /// room for them) and collapsed; or null on a phone's width, where the
  /// sheet covers the bottom of the map instead.
  SidePanelCovers? covers;

  /// Whether the panel shows two columns: the window has room for them and
  /// there is a mode under the focus to show beside it.
  bool get twoColumns => covers?.two != null && _focus.canPop;

  /// How much of the map's left side the panel covers as it stands, open
  /// in one or [twoColumns] or [collapsed], or null on a phone's width.
  double? get cover {
    final covers = this.covers;
    if (covers == null) return null;
    if (_collapsed) return covers.collapsed;
    return twoColumns ? covers.two! : covers.one;
  }

  /// A key for the sheet of the mode at [level] of the focus stack, the
  /// same while that mode stays at that level, so its sheet keeps its
  /// state, such as its scroll, as it moves between the panel's columns.
  GlobalKey sheetKey(int level) {
    final stack = _focus.stack;
    _sheetKeys.removeWhere(
      (at, _) => at.$1 >= stack.length || stack[at.$1] != at.$2,
    );
    return _sheetKeys.putIfAbsent((level, stack[level]), GlobalKey.new);
  }

  final _sheetKeys = <(int, MapFocus), GlobalKey>{};

  /// Whether the panel is collapsed for a full map. Each new focus opens
  /// it again.
  bool get collapsed => _collapsed;
  bool _collapsed = false;

  /// Whether the panel shows the search's results in place of the sheet.
  bool get searchOpen => _searchOpen;
  bool _searchOpen = false;

  /// The search in the panel: the search page's, closing the search
  /// instead of leaving a page when a result is chosen.
  SearchViewModel get search =>
      _search ??= SearchViewModel(close: _leaveSearch);
  SearchViewModel? _search;

  /// Shows the search's results in the panel in place of the sheet.
  void openSearch() {
    if (_searchOpen) return;
    _searchOpen = true;
    notifyListeners();
  }

  /// `/` on a wide window: opens the panel if collapsed and puts the
  /// typing in Nearby's search field. With [twoColumns] and Nearby out of
  /// sight, goes back to Nearby first. Returns false in one column away
  /// from Nearby, which has no search field.
  bool focusSearch() {
    if (!_nearbyShown) {
      if (!twoColumns) return false;
      _focus.reset();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) searchFocus.requestFocus();
      });
    } else if (_collapsed) {
      _togglePanel();
      // The collapsed panel cannot take focus until it is built open.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) searchFocus.requestFocus();
      });
    } else {
      searchFocus.requestFocus();
    }
    openSearch();
    return true;
  }

  /// Takes whether the map is the page on top, and returns whether it has
  /// been yet. Until then nothing on it may take the keyboard's focus, so
  /// the map under a page opened by a deep link does not take it from that
  /// page. After, it stays focusable: making it unfocusable while it holds
  /// focus would take the focus from a page opening over it.
  bool noteOnTop(bool onTop) => _beenOnTop = _beenOnTop || onTop;
  bool _beenOnTop = false;

  /// Gives the map screen the keyboard's focus, for its keys, unless
  /// something on it has it already. The view calls it while the map is
  /// the page on top on a wide window.
  void claimKeys() {
    if (_disposed || keysFocus.hasFocus || !keysFocus.canRequestFocus) return;
    keysFocus.requestFocus();
  }

  /// [claimKeys] after this frame, once however many builds ask. In a
  /// microtask after it, as Flutter applies a focus request in one: a
  /// field focused in the frame's post-frame callbacks has the focus by
  /// then, so the map leaves it.
  void claimKeysAfterFrame() {
    if (_claimKeysQueued) return;
    _claimKeysQueued = true;
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => scheduleMicrotask(() {
        _claimKeysQueued = false;
        claimKeys();
      }),
    );
  }

  bool _claimKeysQueued = false;

  /// Takes the search field's new text and searches for it. The search
  /// stays open while the field has focus, whatever its text.
  void onSearchChanged(String text) {
    search.onQueryChanged(text);
    final open = text.isNotEmpty || searchFocus.hasFocus;
    if (open == _searchOpen) return;
    _searchOpen = open;
    notifyListeners();
  }

  /// Whether the panel shows Nearby, with its search field: as the focus,
  /// or beside it in the first of [twoColumns].
  bool get _nearbyShown =>
      _focus.current is NearbyFocus || (twoColumns && _focus.stack.length == 2);

  /// A search result chosen: closes the search; with Nearby in the first
  /// of [twoColumns], also the second, so the result opens in its place.
  void _leaveSearch() {
    closeSearch();
    if (twoColumns && _focus.stack.length == 2) _focus.pop();
  }

  /// Empties the search field and shows the sheet again, giving the
  /// field's focus back to the map screen.
  void closeSearch() {
    final hadFocus = searchFocus.hasFocus;
    if (searchField.text.isNotEmpty) searchField.clear();
    _search?.onQueryChanged('');
    if (hadFocus) keysFocus.requestFocus();
    if (!_searchOpen) return;
    _searchOpen = false;
    notifyListeners();
  }

  bool get _searching =>
      _searchOpen || searchFocus.hasFocus || searchField.text.isNotEmpty;

  /// Opens the search when its field takes focus, and closes it when the
  /// field loses focus with nothing typed.
  void _onSearchFocusChanged() {
    if (searchFocus.hasFocus) {
      openSearch();
    } else if (_searchOpen && searchField.text.isEmpty) {
      _searchOpen = false;
      notifyListeners();
    }
  }

  /// Esc on a wide window: closes the search if it is open, otherwise goes
  /// back one focus mode. Returns false when there was nothing to do.
  bool escape() {
    if (_searchOpen || searchField.text.isNotEmpty) {
      closeSearch();
      return true;
    }
    return _focus.pop();
  }

  /// Collapses the panel for a full map, closing its search, or opens it
  /// again.
  void toggleCollapsed() {
    _collapsed = !_collapsed;
    if (_collapsed && _searching) closeSearch();
    notifyListeners();
  }

  /// A new focus: opens the panel again and closes its search.
  void onFocusChanged() {
    final wasCollapsed = _collapsed;
    _collapsed = false;
    if (_searchOpen || searchField.text.isNotEmpty) closeSearch();
    if (wasCollapsed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    searchFocus.removeListener(_onSearchFocusChanged);
    _search?.dispose();
    searchField.dispose();
    searchFocus.dispose();
    keysFocus.dispose();
    super.dispose();
  }
}
