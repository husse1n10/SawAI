import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../stops/money.dart';
import '../stops/poi.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// The most to spend at a stop. Closes with the choice.
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key, required this.budget});

  final double? budget;

  /// Null when they went back without choosing.
  static Future<({double? dollars})?> open(BuildContext context, double? budget) => Navigator.of(
    context,
  ).push(MaterialPageRoute<({double? dollars})>(builder: (_) => BudgetScreen(budget: budget)));

  @override
  Widget build(BuildContext context) => _Choices(
    title: S.budget,
    intro: S.budgetSub,
    rows: [
      for (final d in [null, ...budgetChoices])
        _Choice(
          title: d == null ? context.tr(S.noLimit) : dollars(d),
          subtitle: d == null ? null : context.tr(S.aboutPounds(poundsFor(d))),
          selected: d == budget,
          onTap: () => Navigator.of(context).pop((dollars: d)),
        ),
    ],
  );
}

/// The kinds of food they like, as many as they want.
class FoodsScreen extends StatefulWidget {
  const FoodsScreen({super.key, required this.foods, required this.onChanged});

  final Set<Food> foods;
  final Future<void> Function(Set<Food>) onChanged;

  @override
  State<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends State<FoodsScreen> {
  late Set<Food> _foods = widget.foods;

  void _toggle(Food f) {
    setState(() => _foods = _foods.contains(f) ? _foods.difference({f}) : {..._foods, f});
    widget.onChanged(_foods);
  }

  @override
  Widget build(BuildContext context) => _Choices(
    title: S.foods,
    intro: S.foodsSub,
    rows: [
      for (final f in Food.values)
        _Choice(
          title: context.tr(S.food(f)),
          selected: _foods.contains(f),
          onTap: () => _toggle(f),
        ),
    ],
  );
}

class _Choices extends StatelessWidget {
  const _Choices({required this.title, required this.intro, required this.rows});

  final Bi title, intro;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.bg,
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: Gap.xxl),
        children: [
          PageHeader(title: context.tr(title), large: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Gap.xs),
                Text(context.tr(intro), style: context.tBody),
                const SizedBox(height: Gap.l),
                ListGroup(children: rows),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.selected, required this.onTap, this.subtitle});

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: ListRow(
      title: title,
      subtitle: subtitle,
      trailing: selected
          ? const Icon(AppIcons.check, size: 20, color: AppColors.ink)
          : const SizedBox(width: 20),
      onTap: onTap,
      chevron: false,
    ),
  );
}
