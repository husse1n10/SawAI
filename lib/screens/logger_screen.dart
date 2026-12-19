import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../trips/logger_service.dart';
import '../trips/segmenter.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../trips/store.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import '../suggest/record.dart';
import '../suggest/views.dart';
import 'drive_times_screen.dart';
import 'learned_screen.dart';
import 'suggestion_cards.dart';
import 'suggestions_screen.dart';

/// First real screen: records trips in the background and shows today's
/// stops and drives, with export and delete.
class LoggerScreen extends StatefulWidget {
  const LoggerScreen({super.key, required this.repo, required this.onToggleLanguage});

  final LoggerRepo repo;
  final VoidCallback onToggleLanguage;

  @override
  State<LoggerScreen> createState() => _LoggerScreenState();
}

enum _Problem { locationOff, denied, failed }

class _LoggerScreenState extends State<LoggerScreen> with WidgetsBindingObserver {
  bool _running = false;
  bool _busy = false;
  String _state = 'waiting';
  DaySummary _summary = const DaySummary();
  List<TimelineItem> _items = const [];
  Learned _learned = Learned.empty;
  SuggestionCards _cards = SuggestionCards.none;
  _Problem? _problem;
  Timer? _tick;
  DateTime _lastLoad = DateTime(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.repo.listen(_onData);
    _load();
    // Keeps "Last location" and still-open stops current.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.repo.unlisten(_onData);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  void _onData(Object data) {
    if (data is! Map) return;
    final s = data[LoggerMsg.state];
    if (s is String && s != _state && mounted) setState(() => _state = s);
    // A suggestion was made or answered from the notification.
    if (data.containsKey(LoggerMsg.suggestion)) {
      _load();
      return;
    }
    // A fix arrives every 10 s while moving; reload at most every 5 s.
    if (DateTime.now().difference(_lastLoad) > const Duration(seconds: 5)) _load();
  }

  Future<void> _load() async {
    _lastLoad = DateTime.now();
    final running = await widget.repo.isRunning();
    final summary = await widget.repo.summary();
    final items = await widget.repo.timeline();
    final learned = await widget.repo.learned();
    final cards = await widget.repo.suggestionCards();
    if (!mounted) return;
    setState(() {
      _running = running;
      _summary = summary;
      _items = items;
      _learned = learned;
      _cards = cards;
    });
  }

  Future<void> _answer(SuggestionRecord s, SuggestionResponse r) async {
    await widget.repo.respondSuggestion(s.id, r);
    await _load();
    if (!mounted) return;
    switch (r) {
      case SuggestionResponse.add:
        final time = clockBi(s.promised.hour * 60 + s.promised.minute);
        showAppSnack(context, context.tr(S.stopAdded(time)));
      case SuggestionResponse.never:
        showAppSnack(context, context.tr(S.wontSuggest));
      case SuggestionResponse.straight:
        break;
    }
  }

  Future<void> _rate(SuggestionRecord s, bool useful) async {
    await widget.repo.rateSuggestion(s.id, useful: useful);
    await _load();
    if (mounted) showAppSnack(context, context.tr(S.thanks));
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (_running) {
        await widget.repo.stop();
        _state = 'waiting';
      } else {
        final r = await widget.repo.start(arabic: context.isAr);
        _problem = switch (r) {
          StartResult.ok => null,
          StartResult.locationOff => _Problem.locationOff,
          StartResult.denied => _Problem.denied,
          StartResult.failed => _Problem.failed,
        };
      }
    } finally {
      _busy = false;
      await _load();
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(S.deleteConfirmTitle)),
        content: Text(context.tr(S.deleteConfirmBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr(S.cancel)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redInk),
            child: Text(context.tr(S.delete)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repo.deleteAll();
    await _load();
    if (mounted) showAppSnack(context, context.tr(S.deleted));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.ink,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.m, Gap.page, Gap.xxl),
            children: [
              Row(
                children: [
                  const SawLogo(height: 24),
                  const Spacer(),
                  LinkButton(
                    label: context.isAr ? 'English' : 'عربي',
                    onPressed: widget.onToggleLanguage,
                  ),
                ],
              ),
              const SizedBox(height: Gap.xl),
              Text(context.tr(S.loggerTitle), style: context.tH1),
              const SizedBox(height: Gap.xs),
              Text(context.tr(S.loggerSub), style: AppText.of(context, 15, color: AppColors.ink2)),
              const SizedBox(height: Gap.xl),
              if (_cards.active case final active?) ...[
                SuggestionCard(
                  suggestion: active,
                  learned: _learned,
                  onAnswer: (r) => _answer(active, r),
                ),
                const SizedBox(height: Gap.m),
              ],
              _StatusCard(
                running: _running,
                state: _state,
                summary: _summary,
                busy: _busy,
                onToggle: _toggle,
              ),
              if (_problem != null) ...[
                const SizedBox(height: Gap.m),
                _ProblemNote(
                  problem: _problem!,
                  onOpen: _problem == _Problem.locationOff
                      ? widget.repo.openLocationSettings
                      : widget.repo.openAppSettings,
                ),
              ],
              if (_cards.ask case final ask?) ...[
                const SizedBox(height: Gap.m),
                FeedbackCard(
                  suggestion: ask,
                  learned: _learned,
                  onAnswer: (useful) => _rate(ask, useful),
                ),
              ],
              const SizedBox(height: Gap.xxl),
              SectionLabel(context.tr(S.today)),
              if (_items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.m),
                  child: Text(
                    context.tr(S.nothingYet),
                    style: AppText.of(context, 15, color: AppColors.ink2),
                  ),
                )
              else
                ListGroup(
                  dividerIndent: Gap.l + 30 + Gap.m,
                  children: [
                    for (final item in _items) _TimelineRow(item: item, learned: _learned),
                  ],
                ),
              const SizedBox(height: Gap.xxl),
              SectionLabel(context.tr(S.learnedTitle)),
              ListGroup(
                dividerIndent: Gap.l + 30 + Gap.m,
                children: [
                  ListRow(
                    leading: const RowIcon(AppIcons.learned),
                    title: context.tr(S.routinesAndPlaces),
                    subtitle: context.tr(
                      _learned.places.isEmpty
                          ? S.learnedEmpty
                          : S.learnedCount(_learned.places.length, _learned.routines.length),
                    ),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => LearnedScreen(repo: widget.repo)),
                      );
                      _load(); // a place may have been renamed
                    },
                  ),
                  ListRow(
                    leading: const RowIcon(AppIcons.clock),
                    title: context.tr(S.driveTimes),
                    subtitle: context.tr(S.driveTimesRow),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => DriveTimesScreen(repo: widget.repo)),
                    ),
                  ),
                  ListRow(
                    leading: const RowIcon(AppIcons.speak),
                    title: context.tr(S.suggestions),
                    subtitle: context.tr(S.suggestionsRow),
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SuggestionsScreen(repo: widget.repo),
                        ),
                      );
                      _load(); // a place may have been allowed again
                    },
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxl),
              SectionLabel(context.tr(S.yourData)),
              ListGroup(
                dividerIndent: Gap.l + 30 + Gap.m,
                children: [
                  ListRow(
                    leading: const RowIcon(AppIcons.arrowOut),
                    title: context.tr(S.exportData),
                    subtitle: context.tr(S.exportSub),
                    onTap: widget.repo.export,
                  ),
                  ListRow(
                    leading: const RowIcon(AppIcons.trash, color: AppColors.redInk),
                    title: context.tr(S.deleteAll),
                    titleColor: AppColors.redInk,
                    onTap: _confirmDelete,
                    chevron: false,
                  ),
                ],
              ),
              const SizedBox(height: Gap.m),
              Text(context.tr(S.storedHere), style: context.tSmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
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
          _ => S.waitingForGps,
        }),
      if (summary.lastFix != null) context.tr(S.lastFix(_time(context, summary.lastFix!))),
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

class _ProblemNote extends StatelessWidget {
  const _ProblemNote({required this.problem, required this.onOpen});

  final _Problem problem;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final text = switch (problem) {
      _Problem.locationOff => S.locationOff,
      _Problem.denied => S.needLocation,
      _Problem.failed => S.startFailed,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr(text), style: AppText.of(context, 15, color: AppColors.amberInk)),
        if (problem != _Problem.failed)
          LinkButton(label: context.tr(S.openSettings), color: AppColors.ink, onPressed: onOpen),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.item, required this.learned});

  final TimelineItem item;
  final Learned learned;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    switch (item) {
      case StopItem(:final start, :final end, :final placeId):
        final until = end == null ? context.tr(S.stillHere) : _time(context, end);
        final length = context.tr(S.duration((end ?? now).difference(start)));
        return ListRow(
          leading: RowIcon(switch (placeId == null ? PlaceKind.other : learned.kindOf(placeId)) {
            PlaceKind.home => AppIcons.home,
            PlaceKind.campus => AppIcons.campus,
            PlaceKind.other => AppIcons.pin,
          }),
          title: context.tr(learned.label(placeId)),
          subtitle: '${_time(context, start)} – $until · $length',
        );
      case MoveItem(:final start, :final end, :final distanceM, :final mode):
        final km = (distanceM / 1000).toStringAsFixed(1);
        final drive = mode == TripMode.drive;
        return ListRow(
          leading: RowIcon(drive ? AppIcons.car : AppIcons.user),
          title: '${context.tr(drive ? S.drive : S.walk)} · $km ${context.tr(S.km)}',
          subtitle:
              '${_time(context, start)} – ${_time(context, end)} · '
              '${context.tr(S.duration(end.difference(start)))}',
        );
    }
  }
}

String _time(BuildContext context, DateTime t) => clockWithPeriod(context, t.hour * 60 + t.minute);
