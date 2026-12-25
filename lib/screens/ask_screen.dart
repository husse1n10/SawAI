import 'package:material_ui/material_ui.dart';

import '../home/views.dart';
import '../l10n/strings.dart';
import '../privacy/log.dart';
import '../stops/poi.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'directions.dart';
import 'stop_parts.dart';

/// Ask SawAI: questions about the driver's own drives, answered on the
/// phone. Under each question it says whether it was understood here or
/// sent, and if sent, exactly as what.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.repo});

  final LoggerRepo repo;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _Turn {
  _Turn(this.question);

  final String question;
  AskReply? reply;

  /// The study's "did this answer your question?", once answered.
  bool? helped;
}

class _AskScreenState extends State<AskScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();

  /// Kept only while the app is open; questions are not stored.
  final _turns = <_Turn>[];
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final q = (preset ?? _text.text).trim();
    if (q.isEmpty || _busy) return;
    _text.clear();
    final turn = _Turn(q);
    setState(() {
      _turns.add(turn);
      _busy = true;
    });
    _toEnd();
    try {
      final reply = await widget.repo.ask(q, arabic: context.isAr);
      if (mounted) setState(() => turn.reply = reply);
    } on Object catch (e) {
      logProblem('ask', e);
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  Future<void> _speak(String text) async {
    final ok = await widget.repo.speak(text, arabic: context.isAr);
    if (!ok && mounted) showAppSnack(context, context.tr(S.noVoice));
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.card,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.only(bottom: Gap.l),
                children: [
                  PageHeader(
                    title: context.tr(S.askTitle),
                    large: true,
                    back: false,
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        context.tr(S.askSub),
                        style: AppText.of(context, 15, color: AppColors.ink2),
                      ),
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_turns.isEmpty)
                          _Examples(onAsk: _send)
                        else
                          for (final t in _turns) ...[
                            _Question(turn: t),
                            const SizedBox(height: Gap.l),
                            if (t.reply case final r?) ...[
                              _Reply(
                                reply: r,
                                onAsk: _send,
                                onSpeak: _speak,
                                onDirections: (shop) =>
                                    openDirectionsToShop(context, widget.repo, shop),
                              ),
                              if (r.askId case final id?)
                                _DidItAnswer(
                                  helped: t.helped,
                                  onAnswer: (helped) async {
                                    await widget.repo.rateAnswer(id, helped: helped);
                                    if (mounted) setState(() => t.helped = helped);
                                  },
                                ),
                            ] else
                              Text(context.tr(S.askThinking), style: context.tSmall),
                            const SizedBox(height: Gap.xl),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: Tap.min + 8,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                children: [
                  for (final q in S.askQuick)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: Gap.s),
                      child: _Chip(label: context.tr(q), onTap: () => _send(context.tr(q))),
                    ),
                ],
              ),
            ),
            _Composer(controller: _text, busy: _busy, onSend: _send),
          ],
        ),
      ),
    );
  }
}

/// What SawAI can answer, before the first question.
class _Examples extends StatelessWidget {
  const _Examples({required this.onAsk});

  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr(S.askHelp), style: context.tBody),
        const SizedBox(height: Gap.m),
        Wrap(
          spacing: Gap.s,
          runSpacing: Gap.s,
          children: [
            for (final q in S.askExamples)
              _Chip(label: context.tr(q), onTap: () => onAsk(context.tr(q))),
          ],
        ),
      ],
    );
  }
}

/// The driver's question, and what left the phone for it.
class _Question extends StatelessWidget {
  const _Question({required this.turn});

  final _Turn turn;

  @override
  Widget build(BuildContext context) {
    final sent = turn.reply?.sent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.muted,
              borderRadius: BorderRadiusDirectional.only(
                topStart: Radius.circular(20),
                topEnd: Radius.circular(6),
                bottomStart: Radius.circular(20),
                bottomEnd: Radius.circular(20),
              ),
            ),
            child: Text(turn.question, style: AppText.of(context, 15.5, height: 1.4)),
          ),
        ),
        if (turn.reply != null) ...[
          const SizedBox(height: Gap.xs),
          Text(
            context.tr(sent == null ? S.understoodHere : S.sentAs(sent)),
            textAlign: TextAlign.end,
            style: AppText.of(context, 12, color: AppColors.ink3),
          ),
        ],
      ],
    );
  }
}

/// SawAI's answer: plain text, how it knows, then any stops or offers.
class _Reply extends StatelessWidget {
  const _Reply({
    required this.reply,
    required this.onAsk,
    required this.onSpeak,
    required this.onDirections,
  });

  final AskReply reply;
  final ValueChanged<String> onAsk;
  final ValueChanged<String> onSpeak;
  final ValueChanged<Poi> onDirections;

  @override
  Widget build(BuildContext context) {
    final a = reply.answer;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SawIcon(size: 26),
        const SizedBox(width: Gap.m),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(context.tr(a.text), style: AppText.of(context, 15.5, height: 1.5)),
                  ),
                  SpeakButton(onPressed: () => onSpeak(context.tr(a.text))),
                ],
              ),
              if (a.detail case final d?) ...[
                const SizedBox(height: Gap.xs),
                Text(context.tr(d), style: context.tSmall),
              ],
              if (a.ways.isNotEmpty) ...[
                const SizedBox(height: Gap.m),
                _Bordered(
                  children: [
                    for (final w in a.ways)
                      WayRow(
                        option: w,
                        to: a.to,
                        learned: reply.learned,
                        onDirections: onDirections,
                        priceAsked: a.priceAsked,
                      ),
                  ],
                ),
              ],
              if (a.offers.isNotEmpty) ...[
                const SizedBox(height: Gap.m),
                _Bordered(
                  children: [
                    for (final m in a.offers)
                      OfferRow(match: m, learned: reply.learned, onDirections: onDirections),
                  ],
                ),
              ],
              if (a.examples.isNotEmpty) ...[
                const SizedBox(height: Gap.m),
                Wrap(
                  spacing: Gap.s,
                  runSpacing: Gap.s,
                  children: [
                    for (final q in a.examples)
                      _Chip(label: context.tr(q), onTap: () => onAsk(context.tr(q))),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Study mode: one tap to say whether the answer helped.
class _DidItAnswer extends StatelessWidget {
  const _DidItAnswer({required this.helped, required this.onAnswer});

  final bool? helped;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    final style = AppText.of(context, 13, color: AppColors.ink2);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 26 + Gap.m, top: Gap.xs),
      child: helped != null
          ? Text(context.tr(S.noted), style: style)
          : Row(
              children: [
                Flexible(child: Text(context.tr(S.didItAnswer), style: style)),
                const SizedBox(width: Gap.xs),
                LinkButton(label: context.tr(S.yes), onPressed: () => onAnswer(true)),
                LinkButton(label: context.tr(S.no), onPressed: () => onAnswer(false)),
              ],
            ),
    );
  }
}

/// Rows in a white card with a hairline border: the page here is white.
class _Bordered extends StatelessWidget {
  const _Bordered({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      borderColor: AppColors.line,
      child: Column(
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: Gap.l, color: AppColors.line),
            c,
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1,
      child: Material(
        color: AppColors.bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: Tap.min - 4,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            // Sized to the label, also inside a Wrap.
            child: Center(
              widthFactor: 1,
              child: Text(label, style: AppText.of(context, 14, weight: FontWeight.w500)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.busy, required this.onSend});

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Gap.m,
        Gap.s,
        Gap.m,
        Gap.s + MediaQuery.paddingOf(context).bottom,
      ),
      child: TextField(
        controller: controller,
        onSubmitted: (_) => onSend(),
        textInputAction: TextInputAction.send,
        maxLength: 200,
        style: AppText.of(context, 16),
        decoration: InputDecoration(
          hintText: context.tr(S.askHint),
          hintStyle: AppText.of(context, 16, color: AppColors.ink3),
          counterText: '',
          filled: true,
          fillColor: AppColors.bg,
          contentPadding: const EdgeInsetsDirectional.fromSTEB(20, 15, 8, 15),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            borderSide: BorderSide.none,
          ),
          suffixIcon: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: IconButton(
              tooltip: context.tr(S.askSend),
              icon: const Icon(AppIcons.arrowUp, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: AppColors.ink),
              onPressed: busy ? null : onSend,
            ),
          ),
        ),
      ),
    );
  }
}
