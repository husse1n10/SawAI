import 'package:material_ui/material_ui.dart';

import '../drive/compare.dart';
import '../drive/route_time.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/routines.dart';
import '../privacy/log.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/common.dart';

/// How close each drive-time source came to the real drives, and the
/// switch for the online ones.
class DriveTimesScreen extends StatefulWidget {
  const DriveTimesScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<DriveTimesScreen> createState() => _DriveTimesScreenState();
}

class _DriveTimesScreenState extends State<DriveTimesScreen> {
  DriveTimes? _times;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _load().then((_) => _fetch());
  }

  Future<void> _load() async {
    final t = await widget.repo.driveTimes();
    if (mounted) setState(() => _times = t);
  }

  /// Fills in online estimates for past drives that don't have them.
  Future<void> _fetch() async {
    if (_times?.online != true || _times!.privateMode || _checking) return;
    setState(() => _checking = true);
    try {
      if (await widget.repo.fetchEstimates() > 0) await _load();
    } on Object catch (e) {
      logProblem('drive times', e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _setOnline(bool on) async {
    await widget.repo.setOnlineEstimates(on);
    await _load();
    if (on) await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final t = _times;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: t == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(
                    title: context.tr(S.driveTimes),
                    large: true,
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        context.tr(S.driveTimesSub),
                        style: AppText.of(context, 15, color: AppColors.ink2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Gap.l),
                        SectionLabel(context.tr(S.accuracy)),
                        if (t.comparison.drives.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: Gap.s),
                            child: Text(
                              context.tr(S.noDrivesYet),
                              style: AppText.of(context, 15, color: AppColors.ink2),
                            ),
                          )
                        else
                          ListGroup(
                            children: [
                              for (final s in DriveSource.values) _SourceRow(source: s, times: t),
                            ],
                          ),
                        const SizedBox(height: Gap.xxl),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.onlineTitle),
                              subtitle: context.tr(
                                t.privateMode
                                    ? S.privateModeOnline
                                    : _checking
                                    ? S.checkingOnline
                                    : S.onlineSub,
                              ),
                              trailing: AppSwitch(
                                value: t.online && !t.privateMode,
                                onChanged: t.privateMode ? null : _setOnline,
                                semanticLabel: context.tr(S.onlineTitle),
                              ),
                            ),
                          ],
                        ),
                        if (t.comparison.drives.isNotEmpty) ...[
                          const SizedBox(height: Gap.xxl),
                          SectionLabel(context.tr(S.recentDrives)),
                          ListGroup(
                            children: [
                              for (final c in t.comparison.drives.take(10))
                                _DriveRow(check: c, learned: t.learned),
                            ],
                          ),
                        ],
                        const SizedBox(height: Gap.m),
                        Text(context.tr(S.driveTimesFoot), style: context.tSmall),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

Bi _sourceName(DriveSource s) => switch (s) {
  DriveSource.history => S.srcHistory,
  DriveSource.osrm => S.srcOsrm,
  DriveSource.google => S.srcGoogle,
  DriveSource.googleTraffic => S.srcTraffic,
};

Bi _sourceShort(DriveSource s) => switch (s) {
  DriveSource.history => S.shortHistory,
  DriveSource.osrm => S.shortOsrm,
  DriveSource.google => S.shortGoogle,
  DriveSource.googleTraffic => S.shortTraffic,
};

class _SourceRow extends StatelessWidget {
  const _SourceRow({required this.source, required this.times});

  final DriveSource source;
  final DriveTimes times;

  @override
  Widget build(BuildContext context) {
    final acc = times.comparison.accuracy[source];
    final String subtitle;
    if (acc != null) {
      subtitle =
          '${context.tr(S.offBy(acc.typicalError))} · ${context.tr(S.lean(acc.bias))}\n'
          '${context.tr(S.comparedOn(acc.drives))}';
    } else {
      final google = source == DriveSource.google || source == DriveSource.googleTraffic;
      subtitle = context.tr(switch (source) {
        DriveSource.history => S.needsRepeat,
        _ when google && !times.googleReady => S.needsKey,
        _ when times.privateMode => S.onlineIsPrivate,
        _ when !times.online => S.onlineIsOff,
        DriveSource.googleTraffic => S.trafficWaiting,
        _ => S.notComparedYet,
      });
    }
    return ListRow(title: context.tr(_sourceName(source)), subtitle: subtitle);
  }
}

class _DriveRow extends StatelessWidget {
  const _DriveRow({required this.check, required this.learned});

  final DriveCheck check;
  final Learned learned;

  @override
  Widget build(BuildContext context) {
    final trip = check.trip;
    final arrow = context.isRtl ? '←' : '→';
    final start = trip.start;
    final when =
        '${context.tr(S.weekdayShort(start.weekday))} ${start.day}/${start.month} · '
        '${clockWithPeriod(context, minuteOf(start))}';
    final estimates = [
      for (final s in DriveSource.values)
        if (check.estimates[s] case final d?)
          '${context.tr(_sourceShort(s))} ${context.tr(S.duration(d))}',
    ];
    return ListRow(
      title:
          '${context.tr(learned.label(trip.fromPlace))} $arrow ${context.tr(learned.label(trip.toPlace))}',
      subtitle:
          '$when · ${context.tr(S.took(S.duration(check.actual)))}\n'
          '${estimates.isEmpty ? context.tr(S.noEstimates) : estimates.join(' · ')}',
    );
  }
}
