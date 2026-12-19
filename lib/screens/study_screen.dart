import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../study/report.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'learned_screen.dart';

final _code = RegExp(r'^P\d{2}$');

/// Study mode: the participant code, and the way to the report.
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  final _text = TextEditingController();
  String? _current;
  bool _loaded = false, _bad = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final code = await widget.repo.studyCode();
    if (!mounted) return;
    setState(() {
      _current = code;
      _loaded = true;
    });
  }

  Future<void> _join() async {
    final code = _text.text.trim().toUpperCase();
    if (!_code.hasMatch(code)) return setState(() => _bad = true);
    await widget.repo.setStudyCode(code);
    _bad = false;
    await _load();
  }

  Future<void> _leave() async {
    await widget.repo.setStudyCode(null);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final code = _current;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: !_loaded
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(title: context.tr(S.studyTitle), large: true),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Gap.s),
                        Text(context.tr(S.studyIntro), style: context.tBody),
                        const SizedBox(height: Gap.xl),
                        if (code == null) ...[
                          SectionLabel(context.tr(S.studyCode)),
                          TextField(
                            controller: _text,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 3,
                            style: AppText.of(context, 16),
                            decoration: InputDecoration(
                              hintText: 'P01',
                              counterText: '',
                              filled: true,
                              fillColor: AppColors.card,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.row),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _join(),
                          ),
                          if (_bad) ...[
                            const SizedBox(height: Gap.xs),
                            Text(
                              context.tr(S.studyCodeBad),
                              style: context.tSmall.copyWith(color: AppColors.redInk),
                            ),
                          ],
                          const SizedBox(height: Gap.l),
                          PrimaryButton(label: context.tr(S.studyJoin), onPressed: _join),
                        ] else ...[
                          Text(context.tr(S.studyOnAs(code)), style: context.tTitle),
                          const SizedBox(height: Gap.l),
                          PrimaryButton(
                            label: context.tr(S.makeReport),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => StudyReportScreen(repo: widget.repo),
                              ),
                            ),
                          ),
                          const SizedBox(height: Gap.s),
                          Center(
                            child: LinkButton(
                              label: context.tr(S.studyLeave),
                              color: AppColors.ink2,
                              onPressed: _leave,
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

/// The report before it's shared: the participant checks their routines,
/// chooses whether to include their questions, and sees the whole file.
class StudyReportScreen extends StatefulWidget {
  const StudyReportScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<StudyReportScreen> createState() => _StudyReportScreenState();
}

class _StudyReportScreenState extends State<StudyReportScreen> {
  StudyDraft? _draft;
  final _checks = <int, bool>{};
  bool _questions = false;

  @override
  void initState() {
    super.initState();
    widget.repo.studyDraft().then((d) {
      if (mounted) setState(() => _draft = d);
    });
  }

  String get _file => _draft!.encode(checks: _checks, includeQuestions: _questions);

  @override
  Widget build(BuildContext context) {
    final d = _draft;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: d == null
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.only(bottom: Gap.xxl),
                children: [
                  PageHeader(
                    title: context.tr(S.reportTitle),
                    large: true,
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        context.tr(S.reportSub),
                        style: AppText.of(context, 15, color: AppColors.ink2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: Gap.m),
                        Text(
                          context.tr(
                            S.reportSummary(
                              d.participant,
                              d.data.daysRecorded,
                              d.data.trips.length,
                              d.suggestions.length,
                              d.questions,
                            ),
                          ),
                          style: context.tSmall,
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.checkRoutines)),
                        if (d.learned.routines.isEmpty)
                          Text(context.tr(S.noRoutines), style: context.tBody)
                        else ...[
                          ListGroup(
                            children: [
                              for (final (i, r) in d.learned.routines.indexed)
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    RoutineRow(routine: r, learned: d.learned),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, Gap.m),
                                      child: Segmented<bool?>(
                                        options: [
                                          (true, context.tr(S.right)),
                                          (false, context.tr(S.wrong)),
                                        ],
                                        value: _checks[i],
                                        onChanged: (v) => setState(() => _checks[i] = v!),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          const SizedBox(height: Gap.s),
                          Text(context.tr(S.checkRoutinesSub), style: context.tSmall),
                        ],
                        const SizedBox(height: Gap.xxl),
                        ListGroup(
                          children: [
                            ListRow(
                              title: context.tr(S.includeQuestions),
                              subtitle: context.tr(
                                d.asks.isEmpty ? S.noQuestions : S.includeQuestionsSub,
                              ),
                              trailing: AppSwitch(
                                value: _questions,
                                onChanged: d.asks.isEmpty
                                    ? (_) {}
                                    : (on) => setState(() => _questions = on),
                                semanticLabel: context.tr(S.includeQuestions),
                              ),
                              chevron: false,
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.xxl),
                        SectionLabel(context.tr(S.fileContains)),
                        AppCard(
                          padding: const EdgeInsets.all(Gap.m),
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: SelectableText(
                              _file,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.4,
                                color: AppColors.ink2,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Gap.xl),
                        PrimaryButton(
                          label: context.tr(S.shareReport),
                          onPressed: () => widget.repo.shareStudyReport(_file, d.participant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
