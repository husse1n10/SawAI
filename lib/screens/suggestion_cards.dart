import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart' show clockOf, offerLine, stopName, suggestedStop, suggestionTitle;
import '../home/other_stop.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../learn/places.dart';
import '../learn/shop_habits.dart';
import '../suggest/added.dart';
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
    this.other,
    this.onSpeak,
  });

  final SuggestionRecord suggestion;
  final Learned learned;

  /// An offer at this stop, or at another shop on the way.
  final OtherStop? other;
  final ValueChanged<SuggestionResponse> onAnswer;

  /// Reads the title and message aloud.
  final ValueChanged<String>? onSpeak;

  /// What [SuggestionCard] says, for reading aloud.
  static Bi spokenText(SuggestionRecord s, Learned learned) {
    final home = learned.kindOf(s.dest) == PlaceKind.home;
    final stop = suggestedStop(s.stop, s.shop, learned);
    final title = suggestionTitle(s.stop, s.shop, learned);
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
    final stop = suggestedStop(s.stop, s.shop, learned);
    final kind = kindOfShop(s.stop);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  context.tr(suggestionTitle(s.stop, s.shop, learned)),
                  style: context.tH2,
                ),
              ),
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
            context.tr(
              S.suggestWhy(
                S.days(s.weekdays),
                s.extra,
                clockBi(_minutes(s.departAt)),
                kind: kind,
                awayM: s.shop?.alongM,
              ),
            ),
            style: context.tSmall,
          ),
          if (other case OtherStop(choice: final c, :final dest, :final same)?
              when c.offer != null) ...[
            const SizedBox(height: Gap.xs),
            Text(
              context.tr(
                same
                    ? S.offerThere(offerLine(c.offer!))
                    : S.otherWithOffer(
                        stopName(c),
                        offerLine(c.offer!),
                        learned.label(dest),
                        clockOf(c.arriveBy!),
                      ),
              ),
              style: context.tBody,
            ),
          ],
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
              label: context.tr(kind == null ? S.dontSuggest : S.dontSuggestKind(kind)),
              color: AppColors.ink2,
              onPressed: () => onAnswer(SuggestionResponse.never),
            ),
          ),
        ],
      ),
    );
  }
}

/// The stop they said yes to, until they make it: by when they arrive with it,
/// and the way there.
class AddedCard extends StatelessWidget {
  const AddedCard({
    super.key,
    required this.added,
    required this.learned,
    required this.onDirections,
    required this.onSkip,
  });

  final AddedStop added;
  final Learned learned;
  final VoidCallback onDirections;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final s = added.suggestion;
    final home = learned.kindOf(s.dest) == PlaceKind.home;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr(S.yourStop(suggestedStop(s.stop, s.shop, learned))), style: context.tH2),
          const SizedBox(height: Gap.xs),
          Text(
            context.tr(
              S.withThisStop(home ? null : learned.label(s.dest), clockBi(_minutes(s.promised))),
            ),
            style: AppText.of(context, 16, height: 1.4),
          ),
          const SizedBox(height: Gap.l),
          SolidButton(
            label: context.tr(S.directions),
            icon: AppIcons.navigation,
            onPressed: onDirections,
          ),
          const SizedBox(height: Gap.s),
          Text(context.tr(S.directionsNote), textAlign: TextAlign.center, style: context.tSmall),
          Center(
            child: LinkButton(
              label: context.tr(S.notStopping),
              color: AppColors.ink2,
              onPressed: onSkip,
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
            context.tr(S.usefulQuestion(suggestedStop(suggestion.stop, suggestion.shop, learned))),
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
