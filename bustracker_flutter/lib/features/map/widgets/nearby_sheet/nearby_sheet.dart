import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/dependencies_builder/dependencies_builder.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_notices.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet_model.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_stop_row.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:bustracker_flutter/ui/common/section_heading.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:stacked/stacked.dart';

/// The home sheet: favourites as chips, what to do about the rider's
/// location, and the stops nearest first.
///
/// On a wide window the favourite stops are a "Your stops" board at the
/// top instead of chips, and each stop row, there and in the list, shows
/// its next [arrivalCount] buses, counting down between answers. Only
/// while the list is on screen: not under a collapsed panel or the
/// search's results, nor under another page.
class NearbySheet extends StackedView<NearbySheetModel> {
  const NearbySheet({super.key, required this.mapCentre});

  /// Where the map's camera last rested, used while the rider's location is
  /// not available.
  final ValueListenable<LatLng> mapCentre;

  /// The most buses a stop row shows.
  static const arrivalCount = 3;

  /// The "Your stops" heading.
  static const yourStops = 'Your stops';

  /// The list's heading under "Your stops".
  static const nearbyStops = 'Nearby stops';

  /// The key of the row for [naptanId] in the list.
  static Key rowKey(String naptanId) => ValueKey('nearby-stop:$naptanId');

  /// The key of the row for [naptanId] in "Your stops".
  static Key favouriteRowKey(String naptanId) =>
      ValueKey('favourite-stop:$naptanId');

  @override
  Widget builder(
    BuildContext context,
    NearbySheetModel viewModel,
    Widget? child,
  ) => DependenciesBuilder(
    onDependencies: (context) =>
        viewModel.showTimes(isWideLayout(context) && _onScreen(context)),
    builder: (context) => _sheet(context, viewModel),
  );

  Widget _sheet(BuildContext context, NearbySheetModel viewModel) {
    final wide = isWideLayout(context);
    final board = wide && viewModel.favouriteStops.isNotEmpty;
    final hasChips =
        viewModel.favouriteRoutes.isNotEmpty ||
        (!wide && viewModel.favouriteStops.isNotEmpty);
    return MapSheet(
      children: [
        MapSheetHeader(
          title: 'Nearby',
          subtitle: viewModel.fromRider
              ? 'Stops near you'
              : 'Stops near the map centre',
        ),
        if (board) ..._yourStops(viewModel),
        if (hasChips) _FavouriteChips(viewModel: viewModel, stops: !wide),
        LocationNotice(viewModel: viewModel),
        if (viewModel.showInstallCard) InstallCard(viewModel: viewModel),
        const SizedBox(height: 8),
        ..._stopList(context, viewModel, board: board),
      ],
    );
  }

  List<Widget> _stopList(
    BuildContext context,
    NearbySheetModel viewModel, {
    required bool board,
  }) {
    final muted = TextStyle(color: context.palette.muted);
    if (viewModel.failed) {
      return [
        Text('Couldn’t load the stops nearby.', style: muted),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: viewModel.retry,
            child: const Text('Try again'),
          ),
        ),
      ];
    }
    if (viewModel.isLoading) {
      return [Text('Finding stops…', style: muted)];
    }
    if (viewModel.stops.isEmpty) {
      return [Text('No stops nearby.', style: muted)];
    }
    return [
      if (board) _heading(nearbyStops),
      for (final stop in viewModel.stops)
        NearbyStopRow(
          key: rowKey(stop.stop.naptanId),
          stop: stop.stop,
          metres: stop.metres,
          lineNames: stop.summary.lineNames,
          times: _times(viewModel, stop.stop.naptanId),
          onTap: () => viewModel.openStop(stop.stop.naptanId),
        ),
    ];
  }

  /// The favourite stops with their times, a board for the commute.
  List<Widget> _yourStops(NearbySheetModel viewModel) => [
    const SizedBox(height: 12),
    _heading(yourStops),
    for (final summary in viewModel.favouriteStops)
      NearbyStopRow(
        key: favouriteRowKey(summary.stop.naptanId),
        stop: summary.stop,
        times: _times(viewModel, summary.stop.naptanId),
        onTap: () => viewModel.openStop(summary.stop.naptanId),
      ),
  ];

  static Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: SectionHeading(text),
  );

  /// [naptanId]'s next buses, or null for a plain row.
  static StopRowTimes? _times(NearbySheetModel viewModel, String naptanId) {
    final times = viewModel.timesAt(naptanId);
    if (times == null) return null;
    return StopRowTimes(
      arrivals: times.arrivals.arrivals.take(arrivalCount).toList(),
      answeredAt: times.answeredAt,
      ticks: viewModel.timesShown ? viewModel.seconds : null,
      holdAfter: viewModel.timesInterval + const Duration(seconds: 30),
    );
  }

  /// Whether the sheet is on screen: the panel turns its tickers off
  /// while it keeps the sheet hidden, collapsed or under the search's
  /// results, as a page under another does.
  static bool _onScreen(BuildContext context) =>
      TickerMode.valuesOf(context).enabled;

  @override
  NearbySheetModel viewModelBuilder(BuildContext context) =>
      NearbySheetModel(mapCentre: mapCentre);

  @override
  void onViewModelReady(NearbySheetModel viewModel) => viewModel.onReady();
}

class _FavouriteChips extends StatelessWidget {
  const _FavouriteChips({required this.viewModel, required this.stops});

  final NearbySheetModel viewModel;

  /// Whether the favourite stops are chips too, not a board.
  final bool stops;

  @override
  Widget build(BuildContext context) {
    final star = Icon(
      Icons.star_rounded,
      size: 16,
      color: context.palette.muted,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (stops)
            for (final summary in viewModel.favouriteStops)
              ActionChip(
                avatar: star,
                label: Text(_stopLabel(summary.stop)),
                onPressed: () => viewModel.openStop(summary.stop.naptanId),
              ),
          for (final route in viewModel.favouriteRoutes)
            ActionChip(
              avatar: star,
              label: Text('Route ${route.line.name}'),
              onPressed: () => viewModel.openRoute(route),
            ),
        ],
      ),
    );
  }

  static String _stopLabel(BusStop stop) {
    final letter = stop.stopLetter;
    return letter == null || letter.isEmpty
        ? stop.name
        : '${stop.name} ($letter)';
  }
}
