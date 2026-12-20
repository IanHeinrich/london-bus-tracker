import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Shows the steps to add the app to the home screen in a browser with no
/// install prompt.
Future<void> showInstallGuide(BuildContext context, InstallState state) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => InstallGuide(state: state),
    );

/// One step of the guide: what to tap, and a hint where to find it.
@immutable
class InstallStep {
  const InstallStep(this.icon, this.title, this.hint);

  final IconData icon;
  final String title;
  final String hint;
}

/// The numbered steps to add the app to the home screen for [state].
class InstallGuide extends StatelessWidget {
  const InstallGuide({super.key, required this.state});

  final InstallState state;

  static const _iosSafari = [
    InstallStep(
      Icons.ios_share,
      'Tap Share',
      'In Safari’s toolbar, or in the ⋯ menu on newer iPhones.',
    ),
    InstallStep(
      Icons.add_box_outlined,
      'Tap “Add to Home Screen”',
      'Scroll down the list if you don’t see it.',
    ),
    InstallStep(
      Icons.check_circle_outline,
      'Tap Add',
      'Then open it from your home screen.',
    ),
  ];

  static const _iosOther = [
    InstallStep(
      Icons.ios_share,
      'Tap Share',
      'In the address bar, or in the browser’s menu.',
    ),
    InstallStep(
      Icons.add_box_outlined,
      'Tap “Add to Home Screen”',
      'Tap More or scroll down if you don’t see it.',
    ),
    InstallStep(
      Icons.check_circle_outline,
      'Tap Add',
      'Then open it from your home screen.',
    ),
  ];

  static const _androidMenu = [
    InstallStep(
      Icons.more_vert,
      'Open the browser’s menu',
      'The ⋮ button, by the address bar or at the bottom.',
    ),
    InstallStep(
      Icons.add_to_home_screen,
      'Tap “Add to Home screen”',
      'Some browsers call it “Install app”.',
    ),
    InstallStep(
      Icons.check_circle_outline,
      'Confirm',
      'Then open it from your home screen.',
    ),
  ];

  /// The steps for [state]; none where there is nothing to follow.
  static List<InstallStep> stepsFor(InstallState state) => switch (state) {
    InstallState.iosSafari => _iosSafari,
    InstallState.iosOther => _iosOther,
    InstallState.androidMenu => _androidMenu,
    InstallState.unavailable || InstallState.promptable => const [],
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final steps = stepsFor(state);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Add it to your home screen',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'It opens full screen, like any other app.',
            style: TextStyle(fontSize: 14, color: palette.muted),
          ),
          const SizedBox(height: 20),
          for (final (index, step) in steps.indexed)
            _StepRow(number: index + 1, step: step),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.step});

  final int number;
  final InstallStep step;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.accentSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(step.icon, size: 32, color: accent),
                  ),
                ),
                Positioned(
                  top: -6,
                  left: -6,
                  child: Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: palette.card, width: 2),
                    ),
                    child: Text(
                      '$number',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  step.hint,
                  style: TextStyle(fontSize: 13, color: palette.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
