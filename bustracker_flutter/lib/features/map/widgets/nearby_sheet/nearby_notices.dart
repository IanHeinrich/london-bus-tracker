import 'package:bustracker_flutter/features/map/widgets/install_guide/install_guide.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet_model.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// What Nearby says about the rider's location: the rationale before the
/// system prompt, or why it is not being used.
class LocationNotice extends StatelessWidget {
  const LocationNotice({super.key, required this.viewModel});

  /// What Nearby says while the first fix is on its way, and once that
  /// has taken a while.
  static const findingText = 'Finding your location…';
  static const findingSlowText = 'Couldn’t find your location yet';

  final NearbySheetModel viewModel;

  @override
  Widget build(BuildContext context) {
    return switch (viewModel.locationStatus) {
      LocationStatus.granted when viewModel.findingLocation => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              Icons.location_searching,
              size: 18,
              color: context.palette.muted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                viewModel.findingSlow ? findingSlowText : findingText,
                style: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            ),
          ],
        ),
      ),
      LocationStatus.unknown || LocationStatus.granted => const SizedBox(),
      LocationStatus.rationale => _NoticeCard(
        title: 'See the stops near you',
        body:
            'Allow location to list the stops nearest you first. It is used '
            'only while the app is open.',
        actions: [
          TextButton(onPressed: viewModel.notNow, child: const Text('Not now')),
          FilledButton(
            onPressed: viewModel.useMyLocation,
            child: const Text('Use my location'),
          ),
        ],
      ),
      LocationStatus.denied => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: viewModel.useMyLocation,
          icon: const Icon(Icons.my_location, size: 18),
          label: const Text('Use my location'),
        ),
      ),
      // A web page cannot open the browser's settings: it says where to
      // look, and asks again once the rider has allowed it there.
      LocationStatus.deniedForever when kIsWeb => _NoticeCard(
        title: 'Location is blocked for this site',
        body:
            'Allow location in the site settings, from the icon by the '
            'address, then try again.',
        actions: [
          FilledButton(
            onPressed: viewModel.useMyLocation,
            child: const Text('Try again'),
          ),
        ],
      ),
      LocationStatus.deniedForever => _NoticeCard(
        title: 'Location is off for this app',
        body: 'Turn it on in Settings to see the stops near you.',
        actions: [
          FilledButton(
            onPressed: viewModel.openSettings,
            child: const Text('Open settings'),
          ),
        ],
      ),
      LocationStatus.servicesOff => const _NoticeCard(
        title: 'Your phone’s location is off',
        body: 'Turn on location services to see the stops near you.',
      ),
    };
  }
}

/// Offers installing the web app: the browser's own prompt where it gave
/// one, or the steps to follow.
class InstallCard extends StatelessWidget {
  const InstallCard({super.key, required this.viewModel});

  final NearbySheetModel viewModel;

  @override
  Widget build(BuildContext context) {
    final state = viewModel.installState;
    return _NoticeCard(
      title: 'Install London Bus Tracker',
      body: 'Open it from your home screen like any other app.',
      actions: [
        TextButton(
          onPressed: viewModel.notNowInstall,
          child: const Text('Not now'),
        ),
        if (state == InstallState.promptable)
          FilledButton(
            onPressed: viewModel.install,
            child: const Text('Install'),
          )
        else
          FilledButton(
            onPressed: () => showInstallGuide(context, state),
            child: const Text('Show me how'),
          ),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.title,
    required this.body,
    this.actions = const [],
  });

  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(fontSize: 13, color: palette.muted)),
          if (actions.isNotEmpty)
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: actions,
            )
          else
            const SizedBox(height: 4),
        ],
      ),
    );
  }
}
