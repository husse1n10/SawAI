import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart' show clockOf, offerLine, stopName;
import '../home/now.dart';
import '../home/other_stop.dart';
import '../home/views.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/shop_habits.dart';
import '../stops/poi.dart';
import '../suggest/added.dart';
import '../suggest/record.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../trips/logger_service.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'directions.dart';
import 'parts.dart';
import 'settings_screen.dart';
import 'suggestion_cards.dart';

/// Home: where you are, your next drive, the suggestion if there is one,
/// why SawAI is quiet if there isn't, and today's stops and drives.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repo,
    required this.live,
    required this.onToggle,
    required this.onFix,
    required this.onChanged,
    required this.onToggleLanguage,
  });

  final LoggerRepo repo;
  final Live live;

  /// Starts recording.
  final VoidCallback onToggle;

  /// Opens the settings that fix [Live.problem].
  final Future<void> Function() onFix;

  /// Something changed: every tab reloads.
  final VoidCallback onChanged;
  final VoidCallback onToggleLanguage;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  HomeView _v = HomeView.empty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (widget.live.version != old.live.version) _load();
  }

  /// Suggestions already read aloud while the app was open. Deferred ones
  /// aren't: they wait to be seen.
  static final _spoken = <int>{};

  Future<void> _load() async {
    final v = await widget.repo.homeView();
    if (!mounted) return;
    setState(() => _v = v);
    final active = v.cards.active;
    if (v.readAloud && active != null && !active.held && _spoken.add(active.id)) {
      await _speak(context.tr(SuggestionCard.spokenText(active, v.learned)));
    }
  }

  Future<void> _speak(String text) async {
    final ok = await widget.repo.speak(text, arabic: context.isAr);
    if (!ok && mounted) showAppSnack(context, context.tr(S.noVoice));
  }

  Future<void> _answer(SuggestionRecord s, SuggestionResponse r) async {
    await widget.repo.respondSuggestion(s.id, r);
    widget.onChanged();
    if (!mounted) return;
    switch (r) {
      case SuggestionResponse.add:
        showAppSnack(context, context.tr(S.stopAdded(clockAt(s.promised))));
      case SuggestionResponse.never:
        final kind = kindOfShop(s.stop);
        showAppSnack(context, context.tr(kind == null ? S.wontSuggest : S.wontSuggestKind(kind)));
      case SuggestionResponse.straight:
        break;
    }
  }

  /// They changed their mind about a stop they had added.
  Future<void> _skip(AddedStop added) async {
    await widget.repo.respondSuggestion(added.suggestion.id, SuggestionResponse.straight);
    widget.onChanged();
  }

  Future<void> _rate(SuggestionRecord s, bool useful) async {
    await widget.repo.rateSuggestion(s.id, useful: useful);
    widget.onChanged();
    if (mounted) showAppSnack(context, context.tr(S.thanks));
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          repo: widget.repo,
          onToggleLanguage: widget.onToggleLanguage,
          onChanged: widget.onChanged,
        ),
      ),
    );
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    // With the phone's location off or wrong, where the driver is now is
    // unknown.
    final now = switch (widget.live.state) {
      _ when !widget.live.running => _v.now,
      LoggerMsg.locationOff => HomeNow(activity: Activity.off, homeBy: _v.now.homeBy),
      LoggerMsg.locationUnsure => HomeNow(activity: Activity.unsure, homeBy: _v.now.homeBy),
      _ => _v.now,
    };
    final l = _v.learned;
    final live = widget.live;
    final active = now.activity == Activity.unsure ? null : _v.cards.active;
    final ask = _v.cards.ask;
    final today = DateTime.now();
    final goal = now.homeBy;
    final status = switch (now.activity) {
      Activity.off => S.notRecording,
      Activity.waiting => S.waitingStop,
      Activity.unsure => S.whereUnsure,
      Activity.parked => S.atSince(l.label(now.place), clockAt(now.since!)),
      Activity.moving => S.movingSince(clockAt(now.since!)),
    };
    final title = goal == null ? S.weekdayName(today.weekday) : S.homeByTitle(clockBi(goal));
    final dateLine = goal == null
        ? '${today.day}/${today.month}'
        : '${context.tr(S.weekdayName(today.weekday))} ${today.day}/${today.month}';
    const gap = SizedBox(height: Gap.m);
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
                  CircleIconButton(
                    icon: AppIcons.gear,
                    tooltip: context.tr(S.settings),
                    background: Colors.transparent,
                    onPressed: _openSettings,
                  ),
                ],
              ),
              const SizedBox(height: Gap.l),
              Text(context.tr(title), style: context.tH1),
              const SizedBox(height: Gap.xs),
              Text(
                '$dateLine · ${context.tr(status)}',
                style: AppText.of(context, 15, color: AppColors.ink2),
              ),
              const SizedBox(height: Gap.xl),
              if (!live.running) ...[
                _OffCard(busy: live.busy, onStart: widget.onToggle),
                const SizedBox(height: Gap.s),
              ],
              if (live.problem case final p?) ProblemNote(problem: p, onOpen: widget.onFix),
              if (!live.running || live.problem != null) gap,
              if (active != null) ...[
                SuggestionCard(
                  suggestion: active,
                  learned: l,
                  other: _v.other,
                  onAnswer: (r) => _answer(active, r),
                  onSpeak: _speak,
                ),
                gap,
              ],
              if (_v.added case final added? when live.running) ...[
                AddedCard(
                  added: added,
                  learned: l,
                  onDirections: () => openDirections(context, widget.repo, added.at),
                  onSkip: () => _skip(added),
                ),
                gap,
              ],
              if (_TripCard.has(now)) ...[_TripCard(now: now, learned: l), gap],
              if (now.hush case final hush? when active == null && _v.added == null) ...[
                _QuietCard(
                  hush,
                  other: now.late == null ? null : _v.other,
                  learned: l,
                  onDirections: (shop) => openDirectionsToShop(context, widget.repo, shop),
                ),
                gap,
              ],
              if (ask != null) ...[
                FeedbackCard(suggestion: ask, learned: l, onAnswer: (u) => _rate(ask, u)),
                gap,
              ],
              const SizedBox(height: Gap.l),
              SectionLabel(context.tr(S.today)),
              if (_v.timeline.isEmpty)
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
                    for (final item in _v.timeline)
                      TimelineRow(item: item, learned: l, unsure: now.activity == Activity.unsure),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OffCard extends StatelessWidget {
  const _OffCard({required this.busy, required this.onStart});

  final bool busy;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr(S.offTitle), style: context.tH2),
          const SizedBox(height: Gap.xs),
          Text(context.tr(S.offBody), style: context.tBody),
          const SizedBox(height: Gap.l),
          SolidButton(
            label: context.tr(S.startRecording),
            icon: AppIcons.navigation,
            onPressed: busy ? null : onStart,
          ),
        ],
      ),
    );
  }
}

/// The drive that matters now: just finished, under way, or next.
class _TripCard extends StatelessWidget {
  const _TripCard({required this.now, required this.learned});

  final HomeNow now;
  final Learned learned;

  static bool has(HomeNow n) => switch (n.activity) {
    Activity.parked => n.hush != Hush.learning || n.arrival != null || n.next != null,
    Activity.moving => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final big = AppText.of(context, 22, weight: FontWeight.w700, letterSpacing: -0.4, height: 1.2);
    final lines = <Widget>[];
    void line(String text, {Color? color}) => lines.add(
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(
          text,
          style: AppText.of(context, 15, color: color ?? AppColors.ink2, height: 1.35),
        ),
      ),
    );
    void spare(int place, DateTime at) {
      void show(Duration? d, Bi Function(Duration) before, Bi Function(Duration) after) {
        if (d == null) return;
        line(
          context.tr(d.isNegative ? after(-d) : before(d)),
          color: d.isNegative ? AppColors.redInk : AppColors.greenInk,
        );
      }

      show(now.spare(place, at), S.beforeGoal, S.afterGoal);
      show(now.classSpare(place, at), S.beforeClass, S.afterClassStarts);
    }

    final String head;
    final arrival = now.arrival;
    final next = now.next;
    final drive = now.drive;
    if (now.activity == Activity.moving && drive != null) {
      final arrive = drive.arriveAt;
      final to = drive.to;
      head = context.tr(
        arrive == null
            ? S.onTheMove
            : arrive.isAfter(DateTime.now())
            ? S.timeLeft(arrive.difference(DateTime.now()))
            : S.arrivingSoon,
      );
      if (to != null && arrive != null) {
        line(context.tr(S.probablyTo(learned.label(to), clockAt(arrive))));
      }
      if (drive.from case final from?) {
        line(context.tr(S.fromLeftAt(learned.label(from), clockAt(drive.since))));
      }
      if (to != null && arrive != null) spare(to, arrive);
    } else if (arrival != null) {
      head = context.tr(S.arrivedAt(clockAt(arrival.at)));
      if (arrival.from case final from?) {
        line(context.tr(S.tookFrom(arrival.took, learned.label(from))));
      }
      spare(arrival.place, arrival.at);
    } else if (next != null) {
      final leg = next.leg;
      head = context.tr(leg == null ? S.driveTimeUnknown : S.duration(leg.duration));
      final shop = kindOfShop(next.to);
      final to = shop == null ? learned.label(next.to) : S.aCategory(shop);
      final usual = clockAt(next.usual);
      if (next.due case final due?) {
        line(context.tr(S.toClassAt(to, clockAt(due))));
        final latest = next.latest;
        if (latest != null) line(context.tr(S.leaveBy(clockAt(latest))), color: AppColors.ink);
        if (next.usual != latest) line(context.tr(S.usuallyLeaveAt(usual)));
      } else {
        line(
          context.tr(
            next.afterClass ? S.toPlaceAfterClass(to, usual) : S.toPlaceUsually(to, usual),
          ),
        );
      }
      if (next.arriveAt case final arrive?) {
        line(context.tr(S.arriveAround(clockAt(arrive))));
        spare(next.to, arrive);
      }
    } else {
      return AppCard(child: Text(context.tr(S.noDriveToday), style: context.tBody));
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(head, style: big),
          ...lines,
        ],
      ),
    );
  }
}

/// Why SawAI says nothing right now.
class _QuietCard extends StatelessWidget {
  const _QuietCard(this.hush, {required this.learned, required this.onDirections, this.other});

  final Hush hush;
  final Learned learned;

  /// A shop that still fits, when the usual one doesn't.
  final OtherStop? other;
  final ValueChanged<Poi> onDirections;

  @override
  Widget build(BuildContext context) {
    final why = hush.why;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr(S.quietTitle), style: context.tTitle),
          const SizedBox(height: 2),
          Text(context.tr(why), style: context.tBody),
          if (other case OtherStop(:final choice, :final dest)?) ...[
            const SizedBox(height: Gap.s),
            Text(
              [
                S.otherFits(stopName(choice), learned.label(dest), clockOf(choice.arriveBy!)),
                if (choice.offer case final offer?) S.offerThere(offerLine(offer)),
              ].map(context.tr).join(' '),
              style: AppText.of(context, 16, height: 1.4),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: LinkButton(
                label: context.tr(S.directions),
                icon: AppIcons.navigation,
                color: AppColors.ink,
                onPressed: () => onDirections(choice.poi),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
