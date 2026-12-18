import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Main call to action: solid purple capsule. Use once per screen at most.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = 52,
    this.fontSize = 16,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: SolidButton(
        label: label,
        icon: icon,
        onPressed: onPressed,
        color: AppColors.ink,
        height: height,
        fontSize: fontSize,
      ),
    );
  }
}

/// Solid capsule. Dark by default; [color] for other uses.
class SolidButton extends StatelessWidget {
  const SolidButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.color = AppColors.ink,
    this.foreground = Colors.white,
    this.height = 52,
    this.fontSize = 15,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color color;
  final Color foreground;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Material(
        color: color,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const StadiumBorder(),
          splashColor: foreground.withValues(alpha: 0.14),
          child: _ButtonContent(label: label, icon: icon, color: foreground, fontSize: fontSize),
        ),
      ),
    );
  }
}

/// Secondary capsule: soft grey fill, dark label. Optional outline.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.foreground = AppColors.ink,
    this.borderColor,
    this.background = AppColors.muted,
    this.height = 52,
    this.fontSize = 15,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color foreground;
  final Color? borderColor;
  final Color background;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Material(
        color: background,
        shape: StadiumBorder(
          side: borderColor == null ? BorderSide.none : BorderSide(color: borderColor!, width: 1.2),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const StadiumBorder(),
          child: _ButtonContent(label: label, icon: icon, color: foreground, fontSize: fontSize),
        ),
      ),
    );
  }
}

/// Text-only button with a 48px tap area.
class LinkButton extends StatelessWidget {
  const LinkButton({
    super.key,
    required this.label,
    this.onPressed,
    this.color = AppColors.ink2,
    this.icon,
    this.fontSize = 15,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final IconData? icon;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(AppRadius.row),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Tap.min, minWidth: Tap.min),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 6)],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppText.of(context, fontSize, weight: FontWeight.w600, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round icon button (48px tap target). [floating] adds a shadow for
/// buttons that sit on the map.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.size = 48,
    this.iconSize = 22,
    this.background = AppColors.card,
    this.foreground = AppColors.ink,
    this.borderColor,
    this.floating = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;
  final Color? borderColor;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: floating ? AppShadows.float : null,
        ),
        child: Material(
          color: background,
          shape: CircleBorder(
            side: borderColor == null ? BorderSide.none : BorderSide(color: borderColor!, width: 1),
          ),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Icon(icon, size: iconSize, color: foreground),
          ),
        ),
      ),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.color,
    required this.fontSize,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // Works both full-width (Column, Expanded) and inline in a Row,
    // where the width is unbounded and the button sizes to its label.
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedWidth;
        final text = Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.of(context, fontSize, weight: FontWeight.w600, color: color, height: 1.2),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: fontSize + 3, color: color),
                const SizedBox(width: 8),
              ],
              if (bounded) Flexible(child: text) else text,
            ],
          ),
        );
      },
    );
  }
}
