import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../suggest/record.dart';
import '../theme/app_theme.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';

int _minutes(DateTime t) => t.hour * 60 + t.minute;

/// "You can stop at the pharmacy and still be home by 5:55", with the
/// choices from the prototype.
class SuggestionCard extends StatelessWidget {
  const SuggestionCard({
    super.key,
    required this.suggestion,
    required this.learned,
    required this.onAnswer,
    this.onSpeak,
  });

  final SuggestionRecord suggestion;
  final Learned learned;
  final ValueChanged<SuggestionResponse> onAnswer;

  /// Reads the title and message aloud.
  final ValueChanged<String>? onSpeak;

  /// What [SuggestionCard] says, for reading aloud.
  static Bi spokenText(SuggestionRecord s, Learned learned) {
    final home = learned.kindOf(s.dest) == PlaceKind.home;
    final stop = learned.label(s.stop);
    final title = S.suggestTitle(stop);
    final message = S.suggestMessage(
      stop,
      home ? null : learned.label(s.dest),
      clockBi(_minutes(s.promised)),
    );
    return Bi('${title.en}. ${message.en}', '${title.ar}. ${message.ar}');
  }

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final home = learned.kindOf(s.dest) == PlaceKind.home;
    final stop = learned.label(s.stop);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(context.tr(S.suggestTitle(stop)), style: context.tH2)),
              if (onSpeak != null)
                SpeakButton(onPressed: () => onSpeak!(context.tr(spokenText(s, learned)))),
            ],
          ),
          const SizedBox(height: Gap.xs),
          Text(
            context.tr(
              S.suggestMessage(
                stop,
                home ? null : learned.label(s.dest),
                clockBi(_minutes(s.promised)),
              ),
            ),
            style: AppText.of(context, 16, height: 1.4),
          ),
          const SizedBox(height: Gap.xs),
          Text(
            context.tr(S.suggestWhy(S.days(s.weekdays), s.extra, clockBi(_minutes(s.departAt)))),
            style: context.tSmall,
          ),
          if (s.held) ...[
            const SizedBox(height: Gap.xs),
            Text(context.tr(S.heldWhy), style: context.tSmall),
          ],
          const SizedBox(height: Gap.l),
          SolidButton(
            label: context.tr(S.addStop),
            onPressed: () => onAnswer(SuggestionResponse.add),
          ),
          const SizedBox(height: Gap.s),
          SoftButton(
            label: context.tr(home ? S.goStraightHome : S.goStraight),
            onPressed: () => onAnswer(SuggestionResponse.straight),
          ),
          const SizedBox(height: Gap.xs),
          Center(
            child: LinkButton(
              label: context.tr(S.dontSuggest),
              color: AppColors.ink2,
              onPressed: () => onAnswer(SuggestionResponse.never),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one question asked after a suggestion: was it useful?
class FeedbackCard extends StatelessWidget {
  const FeedbackCard({
    super.key,
    required this.suggestion,
    required this.learned,
    required this.onAnswer,
  });

  final SuggestionRecord suggestion;
  final Learned learned;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr(S.usefulQuestion(learned.label(suggestion.stop))),
            style: AppText.of(context, 16, height: 1.4),
          ),
          const SizedBox(height: Gap.m),
          Row(
            children: [
              Expanded(
                child: SoftButton(
                  label: context.tr(S.yes),
                  height: 44,
                  onPressed: () => onAnswer(true),
                ),
              ),
              const SizedBox(width: Gap.s),
              Expanded(
                child: SoftButton(
                  label: context.tr(S.no),
                  height: 44,
                  onPressed: () => onAnswer(false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
