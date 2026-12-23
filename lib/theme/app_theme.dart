import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_text.dart';

export 'app_colors.dart';
export 'app_icons.dart';
export 'app_text.dart';

/// Corner radii: small for rows and chips, larger for cards and sheets.
abstract final class AppRadius {
  static const double row = 12;
  static const double card = 16;
  static const double sheet = 28;
  static const double chip = 999; // capsule (buttons, chips)
}

/// Spacing scale (multiples of 4).
abstract final class Gap {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double page = 16; // horizontal page padding
}

/// Minimum tap target sizes.
abstract final class Tap {
  static const double min = 48; // everywhere
  static const double driving = 64; // driving screens
}

abstract final class AppShadows {
  /// Only for things that float over the map or another surface.
  static List<BoxShadow> get float => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.12),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.05),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
  ];

  /// The bottom sheet over the map.
  static List<BoxShadow> get sheet => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.10),
      blurRadius: 24,
      offset: const Offset(0, -4),
    ),
  ];
}

/// White card. Flat by default: on the grey background it needs no shadow.
BoxDecoration cardDecoration({
  double radius = AppRadius.card,
  Color color = AppColors.card,
  Color? borderColor,
  double borderWidth = 1,
  bool shadow = false,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: borderColor == null ? null : Border.all(color: borderColor, width: borderWidth),
  boxShadow: shadow ? AppShadows.float : null,
);

abstract final class AppTheme {
  static ThemeData build({required bool arabic}) {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent, brightness: Brightness.light)
        .copyWith(
          primary: AppColors.ink,
          onPrimary: Colors.white,
          secondary: AppColors.ink,
          onSecondary: Colors.white,
          surface: AppColors.card,
          onSurface: AppColors.ink,
          onSurfaceVariant: AppColors.ink2,
          outline: AppColors.line,
          outlineVariant: AppColors.line,
          error: AppColors.red,
        );

    final text = AppText.textTheme(arabic)
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      textTheme: text,
      splashFactory: InkRipple.splashFactory,
      splashColor: AppColors.ink.withValues(alpha: 0.05),
      highlightColor: AppColors.ink.withValues(alpha: 0.04),
      hoverColor: AppColors.ink.withValues(alpha: 0.03),
      dividerColor: AppColors.line,
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 0.8, space: 1),
      iconTheme: const IconThemeData(color: AppColors.ink, size: 22),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: AppText.font(arabic, 14, weight: FontWeight.w500, color: Colors.white),
        actionTextColor: Colors.white,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: AppText.font(arabic, 19, weight: FontWeight.w600),
        contentTextStyle: AppText.font(arabic, 15, color: AppColors.ink2, height: 1.45),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
        ),
      ),
      // Greys: the defaults are lilac and pink.
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        hourMinuteColor: _picked(AppColors.ink, AppColors.muted),
        hourMinuteTextColor: _picked(Colors.white, AppColors.ink),
        dayPeriodColor: _picked(AppColors.ink, AppColors.card),
        dayPeriodTextColor: _picked(Colors.white, AppColors.ink),
        dayPeriodBorderSide: const BorderSide(color: AppColors.line),
        dialBackgroundColor: AppColors.muted,
        dialHandColor: AppColors.ink,
        dialTextColor: _picked(Colors.white, AppColors.ink),
        entryModeIconColor: AppColors.ink,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.ink,
        selectionColor: AppColors.ink.withValues(alpha: 0.15),
        selectionHandleColor: AppColors.ink,
      ),
    );
  }
}

/// One colour when chosen, another when not.
Color _picked(Color on, Color off) =>
    WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? on : off);
