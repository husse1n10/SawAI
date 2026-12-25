import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'buttons.dart';

/// Back, or go Home when the screen was opened directly (deep link).
void goBack(BuildContext context) => Navigator.of(context).maybePop();

/// Floating snackbar with an optional action.
void showAppSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
  IconData icon = AppIcons.checkCircle,
  Color iconColor = Colors.white,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      // Snack bars with an action stay up by default; these should not.
      persist: false,
      content: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
      action: actionLabel == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ),
  );
}

/// White rounded card. Flat: the grey page background sets it apart.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.l),
    this.onTap,
    this.color = AppColors.card,
    this.borderColor,
    this.borderWidth = 1,
    this.radius = AppRadius.card,
    this.shadow = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? borderColor;
  final double borderWidth;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Container(
      decoration: cardDecoration(
        radius: radius,
        color: color,
        borderColor: borderColor,
        borderWidth: borderWidth,
        shadow: shadow,
      ),
      child: onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(radius),
                child: content,
              ),
            ),
    );
  }
}

/// Header above a group of rows (sentence case, grey).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.color});

  final String text;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, end: 4, bottom: 8, top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: context.tOverline.copyWith(color: color)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Header for pushed screens: back button, title, optional trailing widget.
/// [large] puts the title under the buttons in a big font (settings-style).
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onBack,
    this.leading,
    this.large = false,
    this.back = true,
  });

  final String title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onBack;
  final Widget? leading;
  final bool large;

  /// False for a tab's root page, which has nothing to go back to.
  final bool back;

  @override
  Widget build(BuildContext context) {
    final back = CircleIconButton(
      icon: AppIcons.back,
      iconSize: 19,
      tooltip: context.tr(S.back),
      background: Colors.transparent,
      foreground: AppColors.ink,
      onPressed: onBack ?? () => goBack(context),
    );
    if (large) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(Gap.xs, 0, Gap.s, Gap.s),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (this.back)
              Row(children: [back, const Spacer(), ?trailing])
            else
              const SizedBox(height: Gap.l),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: Gap.page - Gap.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.tH1),
                  ?subtitle,
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(Gap.xs, Gap.xs, Gap.s, Gap.xs),
      child: Row(
        children: [
          back,
          const SizedBox(width: Gap.xs),
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.of(context, 17, weight: FontWeight.w600, letterSpacing: -0.2),
                ),
                ?subtitle,
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Rounded square with a tinted background and an icon.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.color = AppColors.ink,
    this.background,
    this.size = 40,
    this.iconSize = 21,
    this.radius = 10,
  });

  final IconData icon;
  final Color color;
  final Color? background;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

/// Custom toggle switch (48px tap target). [activeColor] carries meaning:
/// green for protective settings, amber for "paused".
class AppSwitch extends StatelessWidget {
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor = AppColors.ink,
    this.semanticLabel,
  });

  final bool value;

  /// Null when it can't be changed now: faded, and taps do nothing.
  final ValueChanged<bool>? onChanged;
  final Color activeColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      label: semanticLabel,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: SizedBox(
          width: 60,
          height: Tap.min,
          child: Center(
            child: Opacity(
              opacity: onChanged == null ? 0.45 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                width: 51,
                height: 31,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: value ? activeColor : const Color(0xFFE3E3E3),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: value
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  child: Container(
                    width: 27,
                    height: 27,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented control: one choice among a few. Each segment is 48px tall.
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged});

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: Tap.min + 4,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final (v, label) in options)
            Expanded(
              child: Semantics(
                selected: v == value,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: v == value ? AppColors.card : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: v == value
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.of(
                        context,
                        14,
                        weight: v == value ? FontWeight.w600 : FontWeight.w500,
                        color: AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// SawAI wordmark (colored or white).
class SawLogo extends StatelessWidget {
  const SawLogo({super.key, this.height = 26, this.white = false});

  final double height;
  final bool white;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'SawAI',
      image: true,
      child: Image.asset(
        white ? 'assets/logo/sawai_logo_white.png' : 'assets/logo/sawai_logo.png',
        height: height,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

/// SawAI app icon (rounded square).
class SawIcon extends StatelessWidget {
  const SawIcon({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.225),
      child: Image.asset(
        'assets/logo/sawai_icon.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

/// A plain speaker icon that reads something aloud.
class SpeakButton extends StatelessWidget {
  const SpeakButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.tr(S.readAloud),
      icon: const Icon(AppIcons.speaker, size: 22, color: AppColors.ink2),
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
    );
  }
}

/// Bottom-sheet drag handle.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key, this.color = const Color(0xFFD4D4D4)});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 36,
        height: 5,
        margin: const EdgeInsets.only(top: 8, bottom: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}

/// White rounded group of rows with hairline separators (settings-style).
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children, this.dividerIndent = Gap.l});

  final List<Widget> children;

  /// Where separators start; line them up with the row titles.
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.row),
      child: Container(
        width: double.infinity,
        color: AppColors.card,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(height: 1, thickness: 0.8, indent: dividerIndent),
                children[i],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One row in a [ListGroup]: optional leading icon, title, subtitle,
/// trailing widget (or a chevron when tappable).
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.chevron,
    this.titleColor,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Defaults to showing a chevron when [onTap] is set and there's no trailing.
  final bool? chevron;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    final showChevron = chevron ?? (onTap != null && trailing == null);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(Gap.l, 8, Gap.m, 8),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: Gap.m)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppText.of(
                      context,
                      16,
                      weight: FontWeight.w400,
                      color: titleColor,
                      height: 1.3,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(subtitle!, style: context.tSmall),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: Gap.s),
              // With large text a long value wraps, and leaves room for the title.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                child: trailing,
              ),
            ],
            if (showChevron) ...[
              const SizedBox(width: 4),
              const Icon(AppIcons.chevron, color: AppColors.ink3, size: 22),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// A place glyph in a plain circle. Monochrome: [fill] is grey on white
/// cards and white on grey cards.
class GlyphTile extends StatelessWidget {
  const GlyphTile({
    super.key,
    required this.icon,
    this.size = 30,
    this.fill = AppColors.muted,
    this.glyph = AppColors.ink,
  });

  final IconData icon;
  final double size;
  final Color fill;
  final Color glyph;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
      child: Icon(icon, color: glyph, size: size * 0.52),
    );
  }
}

/// Plain list glyph (no tile), as wide as a settings icon so titles line up.
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, this.color = AppColors.ink2});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 30, child: Icon(icon, size: 24, color: color));
}
