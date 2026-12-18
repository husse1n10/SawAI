import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/bi.dart';
import 'app_colors.dart';

/// Typography.
///
/// English uses Inter, the usual stand-in for Apple's SF Pro (which can't be
/// shipped in a web or Android app). Arabic uses IBM Plex Sans Arabic.
/// Each call goes through google_fonts so the right weight file is loaded.
abstract final class AppText {
  static TextStyle font(
    bool arabic,
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double letterSpacing = 0,
  }) {
    final h = height ?? 1.3;
    final base = TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.ink,
      // Arabic script needs more vertical room.
      height: arabic ? (h < 1.45 ? 1.45 : h) : h,
      // Letter spacing breaks Arabic letter joining, so never apply it.
      letterSpacing: arabic ? 0 : letterSpacing,
    );
    final latin = GoogleFonts.inter(textStyle: base);
    final ar = GoogleFonts.ibmPlexSansArabic(textStyle: base);
    final primary = arabic ? ar : latin;
    final secondary = arabic ? latin : ar;
    // Mixed text (e.g. "العربية" in the English UI, or Arabic typed in chat)
    // falls back to the app's other font instead of a generic Noto fallback.
    return primary.copyWith(
      fontFamilyFallback: [
        ...?primary.fontFamilyFallback,
        ?secondary.fontFamily,
        ...?secondary.fontFamilyFallback,
      ],
    );
  }

  static TextStyle of(
    BuildContext context,
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
    double letterSpacing = 0,
  }) => font(
    isArabic(context),
    size,
    weight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  static TextTheme textTheme(bool arabic) {
    TextStyle s(double size, FontWeight w, {double? h, double ls = 0}) =>
        font(arabic, size, weight: w, height: h, letterSpacing: ls);
    return TextTheme(
      displayLarge: s(40, FontWeight.w700, h: 1.1, ls: -1),
      displayMedium: s(34, FontWeight.w700, h: 1.1, ls: -0.8),
      displaySmall: s(30, FontWeight.w700, h: 1.15, ls: -0.6),
      headlineLarge: s(28, FontWeight.w700, h: 1.15, ls: -0.5),
      headlineMedium: s(26, FontWeight.w700, h: 1.15, ls: -0.5),
      headlineSmall: s(22, FontWeight.w600, h: 1.2, ls: -0.3),
      titleLarge: s(20, FontWeight.w600, h: 1.2, ls: -0.3),
      titleMedium: s(16, FontWeight.w600, h: 1.25, ls: -0.1),
      titleSmall: s(14, FontWeight.w600, h: 1.25),
      bodyLarge: s(16, FontWeight.w400, h: 1.45),
      bodyMedium: s(15, FontWeight.w400, h: 1.45),
      bodySmall: s(13, FontWeight.w400, h: 1.4),
      labelLarge: s(15, FontWeight.w600),
      labelMedium: s(13, FontWeight.w600),
      labelSmall: s(11, FontWeight.w600, ls: 0.2),
    );
  }
}

/// Named text styles, so screens read like the design spec.
extension AppTextStyles on BuildContext {
  /// 34 / Bold: big numbers.
  TextStyle get tDisplay =>
      AppText.of(this, 34, weight: FontWeight.w700, height: 1.1, letterSpacing: -0.9);

  /// 30 / Bold: large screen titles (like iOS large titles).
  TextStyle get tH1 =>
      AppText.of(this, 30, weight: FontWeight.w700, height: 1.15, letterSpacing: -0.7);

  /// 20 / Semibold: sheet and card titles.
  TextStyle get tH2 =>
      AppText.of(this, 20, weight: FontWeight.w600, height: 1.2, letterSpacing: -0.35);

  /// 16 / Semibold: list item titles.
  TextStyle get tTitle =>
      AppText.of(this, 16, weight: FontWeight.w600, height: 1.25, letterSpacing: -0.15);

  /// 15 / Regular / secondary color: paragraphs.
  TextStyle get tBody =>
      AppText.of(this, 15, weight: FontWeight.w400, color: AppColors.ink2, height: 1.45);

  /// 13 / Regular / secondary color: helper text.
  TextStyle get tSmall =>
      AppText.of(this, 13, weight: FontWeight.w400, color: AppColors.ink2, height: 1.4);

  /// 13 / Semibold: chips and small buttons.
  TextStyle get tLabel => AppText.of(this, 13, weight: FontWeight.w600);

  /// 13 / Medium / secondary: section headers above grouped lists.
  TextStyle get tOverline =>
      AppText.of(this, 13, weight: FontWeight.w500, color: AppColors.ink2, letterSpacing: 0.1);
}
