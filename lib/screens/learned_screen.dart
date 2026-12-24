import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/routines.dart';
import '../learn/shop_habits.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/common.dart';
import 'drive_times_screen.dart';
import 'stop_parts.dart' show categoryIcon;
import 'suggestions_screen.dart';

/// The Learned tab: places and routines SawAI found in the recorded trips,
/// and how it uses them. Places can be renamed; nothing here leaves the
/// phone.
class LearnedScreen extends StatefulWidget {
  const LearnedScreen({super.key, required this.repo, this.version = 0, this.onChanged});

  final LoggerRepo repo;

  /// Reloads when this changes.
  final int version;

  /// A place was renamed or allowed again: the other tabs reload.
  final VoidCallback? onChanged;

  @override
  State<LearnedScreen> createState() => _LearnedScreenState();
}

class _LearnedScreenState extends State<LearnedScreen> {
  Learned? _learned;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LearnedScreen old) {
    super.didUpdateWidget(old);
    if (widget.version != old.version) _load();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    widget.onChanged?.call();
  }

  Future<void> _load() async {
    final l = await widget.repo.learned();
    if (mounted) setState(() => _learned = l);
  }

  Future<void> _rename(Place place) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: place.name ?? ''),
    );
    if (name == null) return;
    await widget.repo.renamePlace(place.id, name);
    await _load();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = _learned;
    const indent = Gap.l + 30 + Gap.m;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: l == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(
                    title: context.tr(S.learnedTitle),
                    large: true,
                    back: false,
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        context.tr(S.learnedSub),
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
                        SectionLabel(context.tr(S.routines)),
                        if (l.routines.isEmpty && l.shopHabits.isEmpty)
                          _Hint(
                            '${context.tr(S.noRoutines)} ${context.tr(S.daysRecorded(l.daysRecorded))}',
                          )
                        else
                          ListGroup(
                            dividerIndent: indent,
                            children: [
                              for (final r in l.routines.followedBy(l.shopHabits))
                                RoutineRow(routine: r, learned: l),
                            ],
                          ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.places)),
                        if (l.places.isEmpty)
                          _Hint(context.tr(S.noPlaces))
                        else
                          ListGroup(
                            dividerIndent: indent,
                            children: [
                              for (final p in l.placesByVisits)
                                ListRow(
                                  leading: RowIcon(switch (l.kindOf(p.id)) {
                                    PlaceKind.home => AppIcons.home,
                                    PlaceKind.campus => AppIcons.campus,
                                    PlaceKind.other => AppIcons.pin,
                                  }),
                                  title: context.tr(l.label(p.id)),
                                  subtitle: context.tr(S.visits(p.visits)),
                                  onTap: () => _rename(p),
                                ),
                            ],
                          ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.howItDecides)),
                        ListGroup(
                          dividerIndent: indent,
                          children: [
                            ListRow(
                              leading: const RowIcon(AppIcons.clock),
                              title: context.tr(S.driveTimes),
                              subtitle: context.tr(S.driveTimesRow),
                              onTap: () => _open(DriveTimesScreen(repo: widget.repo)),
                            ),
                            ListRow(
                              leading: const RowIcon(AppIcons.speak),
                              title: context.tr(S.suggestions),
                              subtitle: context.tr(S.suggestionsRow),
                              onTap: () => _open(SuggestionsScreen(repo: widget.repo)),
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.m),
                        Text(context.tr(S.learnedFoot), style: context.tSmall),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Owns its text controller, so the controller outlives the closing
/// animation and is disposed only when the dialog is gone.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr(S.rename)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        maxLength: 40,
        decoration: InputDecoration(
          hintText: context.tr(S.nameHint),
          helperText: context.tr(S.nameHelp),
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr(S.cancel))),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(context.tr(S.save)),
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Gap.s),
    child: Text(text, style: AppText.of(context, 15, color: AppColors.ink2)),
  );
}

/// A routine in words: where, which days, when, how long.
class RoutineRow extends StatelessWidget {
  const RoutineRow({super.key, required this.routine, required this.learned});

  final Routine routine;
  final Learned learned;

  @override
  Widget build(BuildContext context) {
    final r = routine;
    final time = clockWithPeriod(context, r.minuteOfDay);
    final duration = S.duration(r.typical);
    final days = context.tr(S.days(r.weekdays));
    final seen = context.tr(S.seenOn(r.count));
    switch (r.type) {
      case RoutineType.trip:
        final arrow = context.isRtl ? '←' : '→';
        return ListRow(
          leading: const RowIcon(AppIcons.car),
          title:
              '${context.tr(learned.label(r.fromPlace))} $arrow ${context.tr(learned.label(r.place))}',
          subtitle:
              '$days · ${context.tr(S.leavesAround(time))} · ${context.tr(S.usually(duration))}\n$seen',
        );
      case RoutineType.stop:
        final next = r.nextPlace, shop = kindOfShop(r.place);
        final way = next == null
            ? null
            : learned.kindOf(next) == PlaceKind.home && learned.places[next]?.name == null
            ? S.onWayHome
            : S.onWayTo(learned.label(next));
        final facts = [
          days,
          context.tr(S.around(time)),
          context.tr(S.about(duration)),
          if (way != null) context.tr(way),
        ];
        return ListRow(
          leading: RowIcon(shop == null ? AppIcons.pin : categoryIcon(shop)),
          title: context.tr(learned.label(r.place)),
          subtitle:
              '${facts.join(' · ')}\n${shop == null ? seen : context.tr(S.seenAtShops(r.count, r.shops))}',
        );
    }
  }
}
