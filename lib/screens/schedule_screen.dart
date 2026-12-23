import 'package:material_ui/material_ui.dart';

import '../home/views.dart';
import '../l10n/strings.dart';
import '../learn/schedule.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';

/// The driver's weekly classes: optional, typed in by hand.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  ScheduleView? _v;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await widget.repo.scheduleView();
    if (mounted) setState(() => _v = v);
  }

  Future<void> _open([ClassTime? editing]) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ClassScreen(
          repo: widget.repo,
          editing: editing,
          // The next class is often as long as the last one entered.
          like: editing ?? _v?.schedule.classes.lastOrNull,
        ),
      ),
    );
    await _load();
  }

  Future<void> _removeAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(S.removeClassesTitle)),
        content: Text(context.tr(S.removeClassesBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr(S.cancel)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redInk),
            child: Text(context.tr(S.remove)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repo.removeClasses();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: v == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(title: context.tr(S.schedule), large: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(context.tr(S.scheduleIntro), style: context.tBody),
                        const SizedBox(height: Gap.xl),
                        for (var day = DateTime.monday; day <= DateTime.sunday; day++)
                          if (v.schedule.on(day) case final classes when classes.isNotEmpty) ...[
                            SectionLabel(context.tr(S.weekdayName(day))),
                            ListGroup(
                              children: [
                                for (final c in classes)
                                  ListRow(
                                    title: context.tr(S.timeRange(c.start, c.end)),
                                    onTap: () => _open(c),
                                  ),
                              ],
                            ),
                            const SizedBox(height: Gap.l),
                          ],
                        SolidButton(label: context.tr(S.addClass), onPressed: _open),
                        if (!v.schedule.isEmpty) ...[
                          const SizedBox(height: Gap.s),
                          Center(
                            child: LinkButton(
                              label: context.tr(S.removeClasses),
                              color: AppColors.redInk,
                              onPressed: _removeAll,
                            ),
                          ),
                          const SizedBox(height: Gap.l),
                          Text(
                            context.tr(v.campusKnown ? S.campusKnown : S.campusUnknown),
                            style: context.tSmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Adds a class, on one or more days, or changes one.
class _ClassScreen extends StatefulWidget {
  const _ClassScreen({required this.repo, this.editing, this.like});

  final LoggerRepo repo;
  final ClassTime? editing, like;

  @override
  State<_ClassScreen> createState() => _ClassScreenState();
}

class _ClassScreenState extends State<_ClassScreen> {
  late final _days = <int>{?widget.editing?.weekday};
  late int _start = widget.like?.start ?? 8 * 60 + 30;
  late int _end = widget.like?.end ?? 10 * 60;

  bool get _timesOk => _end > _start;

  void _toggle(int day) => setState(() {
    // An existing class moves to another day; a new one can have several.
    if (widget.editing != null) {
      _days
        ..clear()
        ..add(day);
    } else if (!_days.remove(day)) {
      _days.add(day);
    }
  });

  Future<int?> _pick(int minutes) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  Future<void> _pickStart() async {
    final t = await _pick(_start);
    if (t == null) return;
    setState(() {
      // The class keeps its length.
      final end = t + _end - _start;
      if (_timesOk && end < 24 * 60) _end = end;
      _start = t;
    });
  }

  Future<void> _pickEnd() async {
    final t = await _pick(_end);
    if (t != null) setState(() => _end = t);
  }

  Future<void> _save() async {
    final now = DateTime.now();
    for (final day in _days) {
      await widget.repo.saveClass(
        ClassTime(id: widget.editing?.id, weekday: day, start: _start, end: _end, since: now),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _remove() async {
    await widget.repo.removeClass(widget.editing!.id!);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    Widget time(Bi title, int minutes, VoidCallback onTap) => ListRow(
      title: context.tr(title),
      trailing: Text(
        clockWithPeriod(context, minutes),
        style: AppText.of(context, 16, color: AppColors.ink2),
      ),
      onTap: onTap,
    );
    final editing = widget.editing != null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: Gap.xxl),
          children: [
            PageHeader(title: context.tr(editing ? S.editClass : S.addClass), large: true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionLabel(context.tr(editing ? S.classDay : S.classDays)),
                  _DayPicker(selected: _days, onTap: _toggle),
                  const SizedBox(height: Gap.xl),
                  ListGroup(
                    children: [
                      time(S.classStarts, _start, _pickStart),
                      time(S.classEnds, _end, _pickEnd),
                    ],
                  ),
                  if (!_timesOk) ...[
                    const SizedBox(height: Gap.s),
                    Text(
                      context.tr(S.classTimesWrong),
                      style: AppText.of(context, 15, color: AppColors.redInk),
                    ),
                  ],
                  const SizedBox(height: Gap.xl),
                  SolidButton(
                    label: context.tr(S.save),
                    onPressed: _days.isEmpty || !_timesOk ? null : _save,
                  ),
                  if (editing) ...[
                    const SizedBox(height: Gap.s),
                    Center(
                      child: LinkButton(
                        label: context.tr(S.removeClass),
                        color: AppColors.redInk,
                        onPressed: _remove,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The seven days in a row; the chosen ones are filled.
class _DayPicker extends StatelessWidget {
  const _DayPicker({required this.selected, required this.onTap});

  final Set<int> selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var day = DateTime.monday; day <= DateTime.sunday; day++) ...[
          if (day > DateTime.monday) const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              button: true,
              selected: selected.contains(day),
              label: context.tr(S.weekdayName(day)),
              excludeSemantics: true,
              onTap: () => onTap(day),
              child: Material(
                color: selected.contains(day) ? AppColors.ink : AppColors.card,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () => onTap(day),
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    height: Tap.min,
                    child: Center(
                      child: Text(
                        context.tr(S.weekdayTiny(day)),
                        maxLines: 1,
                        style: AppText.of(
                          context,
                          14,
                          weight: FontWeight.w600,
                          color: selected.contains(day) ? Colors.white : AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
