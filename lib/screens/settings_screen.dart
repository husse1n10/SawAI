import 'package:material_ui/material_ui.dart';

import '../home/views.dart';
import '../l10n/strings.dart';
import '../stops/money.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/common.dart';
import 'schedule_screen.dart';
import 'stop_prefs_screens.dart';
import 'study_screen.dart';

/// Language, suggestions and the goal, what counts for stops, and each
/// permission with why it's needed.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.repo,
    required this.onToggleLanguage,
    required this.onChanged,
  });

  final LoggerRepo repo;
  final VoidCallback onToggleLanguage;
  final VoidCallback onChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  SettingsView? _v;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's own permission screens.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final v = await widget.repo.settingsView();
    if (mounted) setState(() => _v = v);
  }

  Future<void> _change(Future<void> Function() f) async {
    await f();
    widget.onChanged();
    await _load();
  }

  Future<void> _pickGoal(int? current) async {
    final c = current ?? 18 * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: c ~/ 60, minute: c % 60),
    );
    if (picked == null) return;
    await _change(() => widget.repo.setHomeBy(picked.hour * 60 + picked.minute));
  }

  Future<void> _pickBudget(double? current) async {
    final picked = await BudgetScreen.open(context, current);
    if (picked == null) return;
    await _change(() => widget.repo.setBudget(picked.dollars));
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
                  PageHeader(title: context.tr(S.settings), large: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Gap.l),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.language),
                              trailing: _Value(context.tr(S.languageName)),
                              onTap: widget.onToggleLanguage,
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.suggestions)),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.suggestStops),
                              subtitle: context.tr(S.suggestStopsSub),
                              trailing: AppSwitch(
                                value: v.suggestionsOn,
                                onChanged: (on) => _change(() => widget.repo.setSuggestionsOn(on)),
                                semanticLabel: context.tr(S.suggestStops),
                              ),
                              chevron: false,
                            ),
                            ListRow(
                              title: context.tr(S.readSuggestions),
                              subtitle: context.tr(S.readSuggestionsSub),
                              trailing: AppSwitch(
                                value: v.readAloud,
                                onChanged: (on) => _change(() => widget.repo.setReadAloud(on)),
                                semanticLabel: context.tr(S.readSuggestions),
                              ),
                              chevron: false,
                            ),
                            ListRow(
                              title: context.tr(S.homeBy),
                              subtitle: context.tr(S.homeByHelp),
                              trailing: _Value(
                                v.homeBy == null
                                    ? context.tr(S.noGoal)
                                    : clockWithPeriod(context, v.homeBy!),
                              ),
                              onTap: () => _pickGoal(v.homeBy),
                            ),
                            if (v.homeBy != null)
                              ListRow(
                                title: context.tr(S.removeGoal),
                                onTap: () => _change(() => widget.repo.setHomeBy(null)),
                                chevron: false,
                              ),
                            ListRow(
                              title: context.tr(S.schedule),
                              subtitle: context.tr(S.scheduleSub),
                              trailing: _Value(
                                context.tr(v.classes == 0 ? S.noClasses : S.classCount(v.classes)),
                              ),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ScheduleScreen(repo: widget.repo),
                                  ),
                                );
                                await _change(() async {});
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.stopsSection)),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.student),
                              subtitle: context.tr(S.studentSub),
                              trailing: AppSwitch(
                                value: v.prefs.student,
                                onChanged: (on) => _change(() => widget.repo.setStudent(on)),
                                semanticLabel: context.tr(S.student),
                              ),
                              chevron: false,
                            ),
                            ListRow(
                              title: context.tr(S.budget),
                              subtitle: context.tr(S.budgetSub),
                              trailing: _Value(switch (v.prefs.budget) {
                                final d? => dollars(d),
                                null => context.tr(S.noLimit),
                              }),
                              onTap: () => _pickBudget(v.prefs.budget),
                            ),
                            ListRow(
                              title: context.tr(S.foods),
                              subtitle: context.tr(S.foodsSub),
                              trailing: _Value(
                                context.tr(switch (v.prefs.foods.length) {
                                  0 => S.anyFood,
                                  final n => S.foodCount(n),
                                }),
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => FoodsScreen(
                                    foods: v.prefs.foods,
                                    onChanged: (f) => _change(() => widget.repo.setFoods(f)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.permissions)),
                        ListGroup(
                          children: [
                            for (final p in Perm.values)
                              _PermRow(
                                perm: p,
                                granted: v.granted.contains(p),
                                onAsk: () => _change(() => widget.repo.askPermission(p)),
                              ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.studySection)),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.studyTitle),
                              trailing: _Value(
                                v.studyCode == null
                                    ? context.tr(S.studyIsOff)
                                    : context.tr(S.studyOnAs(v.studyCode!)),
                              ),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => StudyScreen(repo: widget.repo),
                                  ),
                                );
                                await _load();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.aboutTitle)),
                        Text(context.tr(S.aboutText), style: context.tSmall),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.end,
    style: AppText.of(context, 16, color: AppColors.ink2),
  );
}

class _PermRow extends StatelessWidget {
  const _PermRow({required this.perm, required this.granted, required this.onAsk});

  final Perm perm;
  final bool granted;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final (title, why) = switch (perm) {
      Perm.location => (S.permLocation, S.permLocationWhy),
      Perm.notifications => (S.permNotifications, S.permNotificationsWhy),
      Perm.battery => (S.permBattery, S.permBatteryWhy),
    };
    final state = perm == Perm.battery
        ? (granted ? S.unrestricted : S.restricted)
        : (granted ? S.allowed : S.notAllowed);
    return ListRow(
      title: context.tr(title),
      subtitle: context.tr(why),
      trailing: Text(
        context.tr(state),
        textAlign: TextAlign.end,
        style: AppText.of(context, 15, color: granted ? AppColors.ink2 : AppColors.amberInk),
      ),
      onTap: granted ? null : onAsk,
      chevron: !granted,
    );
  }
}
