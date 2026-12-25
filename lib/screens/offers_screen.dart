import 'package:material_ui/material_ui.dart';

import '../home/views.dart';
import '../l10n/strings.dart';
import '../privacy/log.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'directions.dart';
import 'stop_parts.dart';

/// Offers near the driver's usual places and drives. The whole list is
/// downloaded, and matching happens on the phone.
class OffersScreen extends StatefulWidget {
  const OffersScreen({super.key, required this.repo, this.version = 0, this.onChanged});

  final LoggerRepo repo;

  /// Bumped when data may have changed.
  final int version;
  final VoidCallback? onChanged;

  @override
  State<OffersScreen> createState() => _OffersScreenState();
}

class _OffersScreenState extends State<OffersScreen> {
  OffersView _v = OffersView.empty;

  @override
  void initState() {
    super.initState();
    _load(download: true);
  }

  @override
  void didUpdateWidget(OffersScreen old) {
    super.didUpdateWidget(old);
    if (widget.version != old.version) _load();
  }

  Future<void> _load({bool download = false}) async {
    var v = await widget.repo.offersView();
    if (mounted) setState(() => _v = v);
    if (!download || !v.on || !v.hasServer || v.privateMode) return;
    try {
      if (await widget.repo.downloadLists() == 0) return;
    } on Object catch (e) {
      logProblem('lists', e);
      return;
    }
    v = await widget.repo.offersView();
    if (mounted) setState(() => _v = v);
  }

  Future<void> _turnOn() async {
    await widget.repo.setDownloadsOn(true);
    widget.onChanged?.call();
    await _load(download: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.ink,
          onRefresh: () => _load(download: true),
          child: ListView(
            padding: const EdgeInsets.only(bottom: Gap.xxl),
            children: [
              PageHeader(
                title: context.tr(S.offersTitle),
                large: true,
                back: false,
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: Gap.xs),
                  child: Text(
                    context.tr(S.offersSub),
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
                    ..._body(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context) {
    final v = _v;
    if (!v.on) {
      return [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr(S.offersOffTitle), style: context.tTitle),
              const SizedBox(height: 2),
              Text(
                context.tr(
                  !v.hasServer
                      ? S.noServer
                      : v.privateMode
                      ? S.privateModeOnline
                      : S.offersOffBody,
                ),
                style: context.tBody,
              ),
              if (v.hasServer && !v.privateMode) ...[
                const SizedBox(height: Gap.l),
                PrimaryButton(label: context.tr(S.turnOn), onPressed: _turnOn),
              ],
            ],
          ),
        ),
      ];
    }
    if (!v.loaded) {
      return [
        Text(
          context.tr(v.privateMode ? S.askNoOffersPrivate : S.askNoOffersYet),
          style: context.tBody,
        ),
      ];
    }
    return [
      if (v.sample) ...[
        Text(context.tr(S.offersSample), style: context.tSmall.copyWith(color: AppColors.amberInk)),
        const SizedBox(height: Gap.m),
      ],
      if (v.matches.isEmpty)
        Text(context.tr(S.askNoOffersNear), style: context.tBody)
      else
        ListGroup(
          dividerIndent: Gap.l + 30 + Gap.m,
          children: [
            for (final m in v.matches)
              OfferRow(
                match: m,
                learned: v.learned,
                budget: v.budget,
                onDirections: (shop) => openDirectionsToShop(context, widget.repo, shop),
              ),
          ],
        ),
      if (v.elsewhere > 0) ...[
        const SizedBox(height: Gap.s),
        Text(context.tr(S.offersElsewhere(v.elsewhere)), style: context.tSmall),
      ],
    ];
  }
}
