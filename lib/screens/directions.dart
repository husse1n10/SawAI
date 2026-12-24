import 'package:material_ui/material_ui.dart';

import '../drive/route_time.dart';
import '../l10n/strings.dart';
import '../stops/poi.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/common.dart';

/// Opens the driver's map app with the way to [at], and says so if it can't.
/// In private mode it asks first: SawAI sends nothing, but that app may.
Future<void> openDirections(BuildContext context, LoggerRepo repo, LatLng at) async {
  if (await repo.privateMode()) {
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(S.directionsPrivateTitle)),
        content: Text(context.tr(S.directionsPrivate)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr(S.cancel)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr(S.openMap)),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  final opened = await repo.openDirections(at);
  if (!opened && context.mounted) showAppSnack(context, context.tr(S.noMapApp));
}

/// The same, for a shop on the map.
Future<void> openDirectionsToShop(BuildContext context, LoggerRepo repo, Poi shop) =>
    openDirections(context, repo, LatLng(shop.lat, shop.lng));

/// "Directions" beside a shop's name.
class DirectionsButton extends StatelessWidget {
  const DirectionsButton({super.key, required this.name, required this.onPressed});

  final Bi name;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.tr(S.directionsTo(name)),
      icon: const Icon(AppIcons.navigation, size: 20, color: AppColors.ink2),
      constraints: const BoxConstraints(minWidth: Tap.min, minHeight: Tap.min),
      onPressed: onPressed,
    );
  }
}
