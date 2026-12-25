import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../stops/offers.dart';
import '../stops/poi.dart';
import '../stops/rank.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'directions.dart';

IconData categoryIcon(Category? c) => switch (c) {
  Category.pharmacy => AppIcons.pharmacy,
  Category.fuel => AppIcons.fuel,
  Category.bakery => AppIcons.bakery,
  Category.cafe => AppIcons.coffee,
  Category.atm => AppIcons.bank,
  Category.food => AppIcons.food,
  Category.supermarket || null => AppIcons.store,
};

/// A shop on the way: its name, the extra time, the arrival with it, and
/// what else speaks for it.
class WayRow extends StatelessWidget {
  const WayRow({
    super.key,
    required this.option,
    required this.to,
    required this.learned,
    this.onDirections,
    this.priceAsked = false,
  });

  final StopChoice option;

  /// They asked for a price: say so when SawAI doesn't know this one's.
  final bool priceAsked;

  /// Opens the way there in the driver's map app.
  final ValueChanged<Poi>? onDirections;
  final int? to;
  final Learned learned;

  @override
  Widget build(BuildContext context) {
    final facts = [
      context.tr(S.askAdds(option.way.added)),
      if (option.arriveBy case final t?) context.tr(S.askReachBy(learned.label(to), clockOf(t))),
      if (option.late) context.tr(S.laterThanGoal),
      if (priceAsked && option.price == null) context.tr(S.priceUnknown),
    ];
    final reasons = [
      for (final f in option.poi.foods) context.tr(S.food(f)),
      if (option.times > 0) context.tr(S.stoppedHere(option.times)),
      if (option.offer case final o?)
        o.eligibility == Eligibility.students
            ? '${context.tr(offerLine(o))} (${context.tr(S.forStudents)})'
            : context.tr(offerLine(o)),
    ];
    return ListRow(
      leading: RowIcon(categoryIcon(option.way.poi.category)),
      title: context.tr(stopName(option)),
      subtitle: [facts, reasons].where((l) => l.isNotEmpty).map((l) => l.join(' · ')).join('\n'),
      trailing: onDirections == null
          ? null
          : DirectionsButton(name: stopName(option), onPressed: () => onDirections!(option.poi)),
    );
  }
}

/// An offer: who, what, where it is for this driver, and for whom.
class OfferRow extends StatelessWidget {
  const OfferRow({
    super.key,
    required this.match,
    required this.learned,
    this.onDirections,
    this.budget,
  });

  final OfferMatch match;
  final Learned learned;

  /// The most they want to spend at a stop, in dollars.
  final double? budget;

  /// Opens the way there in the driver's map app. Not for the samples: those
  /// businesses don't exist.
  final ValueChanged<Poi>? onDirections;

  @override
  Widget build(BuildContext context) {
    final o = match.offer;
    final where = switch (match) {
      OfferMatch(:final way?, :final toPlace) => S.offersOnWay(learned.label(toPlace), way.added),
      OfferMatch(:final atPlace) => S.offersNear(learned.label(atPlace)),
    };
    final facts = [
      context.tr(o.eligibility == Eligibility.students ? S.forStudents : S.forEveryone),
      if (o.until case final u?) context.tr(S.until('${u.day}/${u.month}')),
      if (overBudget(o, budget)) context.tr(S.overBudget(budget!)),
    ];
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(Gap.l, 10, Gap.m, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: RowIcon(categoryIcon(o.category))),
          const SizedBox(width: Gap.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr(o.business), style: context.tTitle),
                const SizedBox(height: 2),
                Text(context.tr(offerLine(o)), style: context.tBody),
                const SizedBox(height: 2),
                Text(context.tr(where), style: context.tSmall),
                Text(facts.join(' · '), style: context.tSmall),
                if (!o.verified)
                  Text(
                    context.tr(S.notVerified),
                    style: context.tSmall.copyWith(color: AppColors.amberInk),
                  ),
              ],
            ),
          ),
          if (onDirections != null && !o.sample)
            DirectionsButton(name: o.business, onPressed: () => onDirections!(o.asPoi)),
        ],
      ),
    );
  }
}
