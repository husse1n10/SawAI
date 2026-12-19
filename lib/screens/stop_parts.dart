import 'package:material_ui/material_ui.dart';

import '../ask/answer.dart';
import '../l10n/strings.dart';
import '../learn/learned.dart';
import '../stops/offers.dart';
import '../stops/poi.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

IconData categoryIcon(Category? c) => switch (c) {
  Category.pharmacy => AppIcons.pharmacy,
  Category.fuel => AppIcons.fuel,
  Category.bakery => AppIcons.bakery,
  Category.cafe => AppIcons.coffee,
  Category.atm => AppIcons.bank,
  Category.supermarket || null => AppIcons.store,
};

/// A shop on the way: its name, the extra time, and the arrival with it.
class WayRow extends StatelessWidget {
  const WayRow({super.key, required this.option, required this.to, required this.learned});

  final WayOption option;
  final int? to;
  final Learned learned;

  @override
  Widget build(BuildContext context) {
    final facts = [
      context.tr(S.askAdds(option.way.added)),
      if (option.arriveBy case final t?) context.tr(S.askReachBy(learned.label(to), clockOf(t))),
    ];
    return ListRow(
      leading: RowIcon(categoryIcon(option.way.poi.category)),
      title: context.tr(poiName(option.way.poi)),
      subtitle: facts.join(' · '),
    );
  }
}

/// An offer: who, what, where it is for this driver, and for whom.
class OfferRow extends StatelessWidget {
  const OfferRow({super.key, required this.match, required this.learned});

  final OfferMatch match;
  final Learned learned;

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
                Text(context.tr(o.headline), style: context.tBody),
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
        ],
      ),
    );
  }
}
