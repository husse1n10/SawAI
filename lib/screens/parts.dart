import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../theme/app_theme.dart';
import '../trips/logger_service.dart';
import '../trips/segmenter.dart';
import '../trips/store.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';

/// Why recording couldn't start, or records nothing.
enum StartProblem { locationOff, locationUnsure, denied, failed }

/// The recording state the app shell keeps and every tab reads.
class Live {
  const Live({
    this.running = false,
    this.state = 'waiting',
    this.busy = false,
    this.problem,
    this.version = 0,
  });

  final bool running;

  /// The recording service's last report: 'moving', 'still', 'waiting',
  /// 'locationOff' or 'locationUnsure'.
  final String state;

  /// Starting or stopping.
  final bool busy;
  final StartProblem? problem;

  /// Goes up whenever the data may have changed. Tabs reload on a change.
  final int version;
}

/// "4:35 PM" as a [Bi], for strings that take a time.
Bi clockAt(DateTime t) => clockBi(t.hour * 60 + t.minute);

/// Recording on or off, today's counts, and the button to change it.
class RecordingCard extends StatelessWidget {
  const RecordingCard({
    super.key,
    required this.running,
    required this.state,
    required this.summary,
    required this.busy,
    required this.onToggle,
  });

  final bool running;
  final String state;
  final DaySummary summary;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final detail = <String>[
      if (running)
        context.tr(switch (state) {
          'moving' => S.moving,
          'still' => S.atAStop,
          LoggerMsg.locationOff => S.locationIsOff,
          LoggerMsg.locationUnsure => S.locationIsUnsure,
          _ => S.waitingForGps,
        }),
      if (summary.lastFix != null) context.tr(S.lastFix(timeOf(context, summary.lastFix!))),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr(running ? S.recording : S.off),
            style: AppText.of(
              context,
              22,
              weight: FontWeight.w700,
              color: running ? AppColors.greenInk : AppColors.ink2,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(detail.join(' · '), style: AppText.of(context, 15, color: AppColors.ink2)),
          ],
          const SizedBox(height: Gap.xs),
          Text(
            context.tr(S.todayCounts(summary.fixes, summary.stops, summary.drives)),
            style: context.tSmall,
          ),
          const SizedBox(height: Gap.l),
          if (running)
            SoftButton(
              label: context.tr(S.stopRecording),
              icon: AppIcons.stop,
              onPressed: busy ? null : onToggle,
            )
          else
            SolidButton(
              label: context.tr(S.startRecording),
              icon: AppIcons.navigation,
              onPressed: busy ? null : onToggle,
            ),
        ],
      ),
    );
  }
}

/// What to do when recording couldn't start, or records nothing.
class ProblemNote extends StatelessWidget {
  const ProblemNote({super.key, required this.problem, required this.onOpen});

  final StartProblem problem;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final text = switch (problem) {
      StartProblem.locationOff => S.locationOff,
      StartProblem.locationUnsure => S.locationUnsure,
      StartProblem.denied => S.needLocation,
      StartProblem.failed => S.startFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr(text), style: AppText.of(context, 15, color: AppColors.amberInk)),
        // The other two aren't about a setting.
        if (problem == StartProblem.locationOff || problem == StartProblem.denied)
          LinkButton(label: context.tr(S.openSettings), color: AppColors.ink, onPressed: onOpen),
      ],
    );
  }
}

/// One stop or drive in the day's timeline.
class TimelineRow extends StatelessWidget {
  const TimelineRow({super.key, required this.item, required this.learned, this.unsure = false});

  final TimelineItem item;
  final Learned learned;

  /// Whether the driver is still at the last stop isn't known.
  final bool unsure;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    switch (item) {
      case StopItem(:final start, :final end, :final placeId):
        final until = end == null ? context.tr(S.stillHere) : timeOf(context, end);
        final length = context.tr(S.duration((end ?? now).difference(start)));
        return ListRow(
          leading: RowIcon(switch (placeId == null ? PlaceKind.other : learned.kindOf(placeId)) {
            PlaceKind.home => AppIcons.home,
            PlaceKind.campus => AppIcons.campus,
            PlaceKind.other => AppIcons.pin,
          }),
          title: context.tr(learned.label(placeId)),
          subtitle: end == null && unsure
              ? context.tr(S.arrivedAt(clockAt(start)))
              : '${timeOf(context, start)} – $until · $length',
        );
      case MoveItem(:final start, :final end, :final distanceM, :final mode):
        final km = (distanceM / 1000).toStringAsFixed(1);
        final drive = mode == TripMode.drive;
        return ListRow(
          leading: RowIcon(drive ? AppIcons.car : AppIcons.user),
          title: '${context.tr(drive ? S.drive : S.walk)} · $km ${context.tr(S.km)}',
          subtitle:
              '${timeOf(context, start)} – ${timeOf(context, end)} · '
              '${context.tr(S.duration(end.difference(start)))}',
        );
    }
  }
}

/// "4:35 PM" for a moment today.
String timeOf(BuildContext context, DateTime t) => clockWithPeriod(context, t.hour * 60 + t.minute);
