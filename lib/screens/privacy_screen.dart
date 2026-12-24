import 'package:material_ui/material_ui.dart';

import '../ask/server.dart';
import '../home/views.dart';
import '../l10n/strings.dart';
import '../privacy/log.dart';
import '../privacy/sent.dart';
import '../stops/poi.dart';
import '../theme/app_theme.dart';
import '../trips/logger_repo.dart';
import '../trips/phone_use.dart';
import '../widgets/buttons.dart';
import '../widgets/common.dart';
import 'parts.dart';

/// Privacy: recording on or off, every request that left the phone, and
/// export and delete.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({
    super.key,
    required this.repo,
    required this.live,
    required this.onToggle,
    required this.onFix,
    required this.onChanged,
  });

  final LoggerRepo repo;
  final Live live;
  final VoidCallback onToggle;
  final Future<void> Function() onFix;
  final VoidCallback onChanged;

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  PrivacyView _v = PrivacyView.empty;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PrivacyScreen old) {
    super.didUpdateWidget(old);
    if (widget.live.version != old.live.version) _load();
  }

  Future<void> _load() async {
    final v = await widget.repo.privacyView();
    if (mounted) setState(() => _v = v);
  }

  Future<void> _setOnline(bool on) async {
    await widget.repo.setOnlineEstimates(on);
    await _load();
    if (!on) return;
    setState(() => _checking = true);
    try {
      if (await widget.repo.fetchEstimates() > 0) widget.onChanged();
    } on Object catch (e) {
      logProblem('drive times', e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _setPrivate(bool on) async {
    await widget.repo.setPrivateMode(on);
    widget.onChanged();
    await _load();
  }

  Future<void> _setPhoneUse(bool on) async {
    final ask = on && _v.phoneUseAccess != PhoneUseAccess.allowed;
    if (ask && !await _explainPhoneUse()) return;
    await widget.repo.setPhoneUse(on);
    if (ask) await widget.repo.openPhoneUseSettings();
    await _load();
  }

  /// Android's permission is wider than what SawAI uses, so say so first.
  Future<bool> _explainPhoneUse() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(S.phoneUseAskTitle)),
        content: Text(context.tr(S.phoneUseAskBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr(S.cancel)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr(S.openSettings)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _setAskOnline(bool on) async {
    await widget.repo.setAskOnline(on);
    await _load();
  }

  Future<void> _setDownloads(bool on) async {
    await widget.repo.setDownloadsOn(on);
    await _load();
    if (!on) return;
    try {
      if (await widget.repo.downloadLists() > 0) widget.onChanged();
    } on Object catch (e) {
      logProblem('lists', e);
    }
    await _load();
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(S.deleteConfirmTitle)),
        content: Text(context.tr(S.deleteConfirmBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr(S.cancel)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.redInk),
            child: Text(context.tr(S.delete)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repo.deleteAll();
    widget.onChanged();
    if (mounted) showAppSnack(context, context.tr(S.deleted));
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live;
    final private = _v.privateMode;
    const indent = Gap.l + 30 + Gap.m;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.ink,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.only(bottom: Gap.xxl),
            children: [
              PageHeader(
                title: context.tr(S.privacyTitle),
                large: true,
                back: false,
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: Gap.xs),
                  child: Text(
                    context.tr(S.privacySub),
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
                    SectionLabel(context.tr(S.recordingLabel)),
                    RecordingCard(
                      running: live.running,
                      state: live.state,
                      summary: _v.today,
                      busy: live.busy,
                      onToggle: widget.onToggle,
                    ),
                    if (live.problem case final p?) ...[
                      const SizedBox(height: Gap.s),
                      ProblemNote(problem: p, onOpen: widget.onFix),
                    ],
                    // iPhones don't say.
                    if (_v.phoneUseAccess != PhoneUseAccess.none) ...[
                      const SizedBox(height: Gap.xxl),
                      SectionLabel(context.tr(S.phoneUse)),
                      ListGroup(
                        children: [
                          ListRow(
                            title: context.tr(S.phoneUseTitle),
                            subtitle: context.tr(S.phoneUseSub),
                            trailing: AppSwitch(
                              value: _v.phoneUse,
                              onChanged: _setPhoneUse,
                              semanticLabel: context.tr(S.phoneUseTitle),
                            ),
                            chevron: false,
                          ),
                        ],
                      ),
                      if (_v.phoneUse && _v.phoneUseAccess == PhoneUseAccess.denied) ...[
                        const SizedBox(height: Gap.s),
                        _PhoneUseDenied(repo: widget.repo),
                      ],
                    ],
                    const SizedBox(height: Gap.xxl),
                    SectionLabel(context.tr(S.leftPhone)),
                    ListGroup(
                      children: [
                        ListRow(
                          title: context.tr(S.privateMode),
                          subtitle: context.tr(S.privateModeSub),
                          trailing: AppSwitch(
                            value: private,
                            onChanged: _setPrivate,
                            semanticLabel: context.tr(S.privateMode),
                          ),
                          chevron: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.m),
                    ListGroup(
                      children: [
                        ListRow(
                          title: context.tr(S.onlineTitle),
                          subtitle: context.tr(_checking ? S.checkingOnline : S.onlineSub),
                          trailing: AppSwitch(
                            value: _v.online && !private,
                            onChanged: private ? null : _setOnline,
                            semanticLabel: context.tr(S.onlineTitle),
                          ),
                          chevron: false,
                        ),
                        ListRow(
                          title: context.tr(S.askOnlineTitle),
                          subtitle: context.tr(S.askOnlineSub),
                          trailing: AppSwitch(
                            value: _v.askOnline && !private,
                            onChanged: _v.hasServer && !private ? _setAskOnline : null,
                            semanticLabel: context.tr(S.askOnlineTitle),
                          ),
                          chevron: false,
                        ),
                        ListRow(
                          title: context.tr(S.downloadsTitle),
                          subtitle: context.tr(S.downloadsSub),
                          trailing: AppSwitch(
                            value: _v.downloads && !private,
                            onChanged: _v.hasServer && !private ? _setDownloads : null,
                            semanticLabel: context.tr(S.downloadsTitle),
                          ),
                          chevron: false,
                        ),
                      ],
                    ),
                    if (private || !_v.hasServer) ...[
                      const SizedBox(height: Gap.s),
                      Text(
                        context.tr(private ? S.privateModeNote : S.noServer),
                        style: context.tSmall,
                      ),
                    ],
                    const SizedBox(height: Gap.m),
                    if (_v.sent.isEmpty)
                      Text(context.tr(S.nothingLeft), style: context.tBody)
                    else ...[
                      ListGroup(
                        children: [for (final r in _v.sent) _SentRow(r: r, view: _v)],
                      ),
                      const SizedBox(height: Gap.s),
                      Text(context.tr(S.sentTotal(_v.sentTotal)), style: context.tSmall),
                    ],
                    const SizedBox(height: Gap.xxl),
                    SectionLabel(context.tr(S.yourData)),
                    ListGroup(
                      dividerIndent: indent,
                      children: [
                        ListRow(
                          leading: const RowIcon(AppIcons.arrowOut),
                          title: context.tr(S.exportData),
                          subtitle: context.tr(S.exportSub),
                          onTap: widget.repo.export,
                        ),
                        ListRow(
                          leading: const RowIcon(AppIcons.trash, color: AppColors.redInk),
                          title: context.tr(S.deleteAll),
                          titleColor: AppColors.redInk,
                          onTap: _confirmDelete,
                          chevron: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.m),
                    Text(context.tr(S.storedHere), style: context.tSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Turned on here, but not in Android's settings.
class _PhoneUseDenied extends StatelessWidget {
  const _PhoneUseDenied({required this.repo});

  final LoggerRepo repo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(S.phoneUseDenied),
          style: AppText.of(context, 15, color: AppColors.amberInk),
        ),
        LinkButton(
          label: context.tr(S.openSettings),
          color: AppColors.ink,
          onPressed: repo.openPhoneUseSettings,
        ),
        // Android 15 locks it for apps that didn't come from a store.
        Text(context.tr(S.phoneUseRestricted), style: context.tSmall),
        LinkButton(
          label: context.tr(S.appInfo),
          color: AppColors.ink,
          onPressed: repo.openAppSettings,
        ),
      ],
    );
  }
}

/// One request: to whom, between which places, and exactly what it carried.
class _SentRow extends StatelessWidget {
  const _SentRow({required this.r, required this.view});

  final SentRecord r;
  final PrivacyView view;

  @override
  Widget build(BuildContext context) {
    final when = '${context.tr(S.weekdayShort(r.at.weekday))} ${r.at.day}/${r.at.month}';
    final failed = [if (!r.ok) context.tr(S.failed)];
    final arrow = context.isRtl ? '←' : '→';
    switch (r.service) {
      case SawaiServer.askService:
        return ListRow(
          title: context.tr(S.serviceAsk),
          subtitle: [
            '$when · ${timeOf(context, r.at)}',
            context.tr(S.sentWhat(r.payload)),
            ...failed,
          ].join(' · '),
        );
      case mapAppService:
        return ListRow(
          title: context.tr(S.serviceMapApp),
          subtitle: '$when · ${timeOf(context, r.at)} · ${context.tr(S.gaveWhat(r.payload))}',
        );
      case SawaiServer.listService:
        final cat = Category.values.asNameMap()[r.payload.replaceFirst('pois/', '')];
        return ListRow(
          title: context.tr(S.serviceList),
          subtitle: [
            '$when · ${timeOf(context, r.at)}',
            context.tr(S.sentNothing(cat == null ? S.offersList : S.categories(cat))),
            ...failed,
          ].join(' · '),
        );
    }
    final service = switch (r.service) {
      'osrm' => S.srcOsrm,
      'google' => S.srcGoogle,
      'googleTraffic' => S.srcTraffic,
      final other => Bi.same(other),
    };
    final places =
        '${context.tr(view.learned.label(r.fromPlace))} $arrow '
        '${context.tr(view.learned.label(r.toPlace))}';
    final facts = [
      '$when · ${timeOf(context, r.at)}',
      context.tr(S.sentWhat(r.payload)),
      ...failed,
    ];
    return ListRow(title: '${context.tr(service)} · $places', subtitle: facts.join(' · '));
  }
}
