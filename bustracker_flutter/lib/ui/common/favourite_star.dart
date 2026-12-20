import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:flutter/material.dart';

/// The star on the Stop and Route sheets. Tapping it calls [onToggle],
/// which answers why the change failed, or null; a failure is shown as a
/// snack bar.
class FavouriteStar extends StatelessWidget {
  const FavouriteStar({
    super.key,
    required this.starred,
    required this.onToggle,
  });

  final bool starred;
  final Future<Object?> Function() onToggle;

  static const addTooltip = 'Add to favourites';
  static const removeTooltip = 'Remove from favourites';

  /// What the rider is told when a change fails with [error].
  static String failureText(Object error) => error is FavouritesFullException
      ? 'You have the most favourites allowed. Remove one first.'
      : 'Couldn’t update your favourites. Try again.';

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: starred ? removeTooltip : addTooltip,
      isSelected: starred,
      icon: const Icon(Icons.star_outline_rounded),
      selectedIcon: Icon(
        Icons.star_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
      onPressed: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final error = await onToggle();
        if (error == null) return;
        messenger?.showSnackBar(SnackBar(content: Text(failureText(error))));
      },
    );
  }
}
