import 'package:material_ui/material_ui.dart';

/// Colors.
///
/// True neutrals (no blue or violet cast), black for every action, the logo's
/// purple only where SawAI itself speaks, and the three status colors.
/// The logo keeps its own gradient; nothing else uses one.
abstract final class AppColors {
  // Surfaces
  static const Color bg = Color(0xFFF4F4F4); // page background
  static const Color card = Color(0xFFFFFFFF);
  static const Color muted = Color(0xFFECECEC); // fills: chips, tracks, secondary buttons
  static const Color line = Color(0xFFE3E3E3); // separators and hairlines

  // Text. Also the action color: buttons, links, switches, selection.
  static const Color ink = Color(0xFF111111); // main text, buttons
  static const Color ink2 = Color(0xFF6B6B6B); // secondary text
  static const Color ink3 = Color(0xFFA3A3A3); // hints, disabled

  // Dark surfaces (voice, maneuver banner, offer cards, demo panel)
  static const Color night = Color(0xFF111111);
  static const Color night2 = Color(0xFF1F1F1F);

  // SawAI's own voice: the purple from the logo. Only for things SawAI says
  // or draws (route, "Best fit", talk/mic), never for ordinary buttons.
  static const Color accent = Color(0xFF6C47FF);
  static const Color accentInk = Color(0xFF5634E0); // text on light tints
  static const Color accentTint = Color(0xFFEEEAFF);

  // Other logo colors. Decoration only, never for buttons or status.
  static const Color orange = Color(0xFFFF7A3D);
  static const Color pink = Color(0xFFEC4B7C);
  static const Color purple = accent;

  // Drawn map (light style, no map service behind it).
  static const Color mapLand = Color(0xFFF4F2ED);
  static const Color mapPark = Color(0xFFD7EBC9);
  static const Color mapHills = Color(0xFFE9E6DC);
  static const Color mapWater = Color(0xFFAFD5F3);
  static const Color mapRoad = Color(0xFFFFFFFF);
  static const Color mapRoadEdge = Color(0xFFDCD8CF);
  static const Color mapHighway = Color(0xFFFCE2A0);
  static const Color mapHighwayEdge = Color(0xFFE9C46A);
  // Route in the app's purple, so it never passes for a real map app.
  static const Color mapRoute = accent;
  static const Color mapRouteEdge = Color(0xFF4A2BD0);
  static const Color mapLabel = Color(0xFF6E6A62);

  // Status colors (teacher's rule):
  // green = safe/good, amber = pending/waiting, red = danger/problem.
  static const Color green = Color(0xFF12A36B);
  static const Color amber = Color(0xFFF5A524);
  static const Color red = Color(0xFFE5484D);

  // Darker tones of the status colors for small text on light tints,
  // so labels stay readable (amber text on white is too faint).
  static const Color greenInk = Color(0xFF0B7A50);
  static const Color amberInk = Color(0xFF8F5A00);
  static const Color redInk = Color(0xFFC42D32);
}

/// Status meaning, always mapped to the same color.
enum Tone { good, pending, danger, neutral }

extension ToneColors on Tone {
  /// Solid color for dots, icons, bars and borders.
  Color get color => switch (this) {
    Tone.good => AppColors.green,
    Tone.pending => AppColors.amber,
    Tone.danger => AppColors.red,
    Tone.neutral => AppColors.ink2,
  };

  /// Readable text color on a light tint.
  Color get ink => switch (this) {
    Tone.good => AppColors.greenInk,
    Tone.pending => AppColors.amberInk,
    Tone.danger => AppColors.redInk,
    Tone.neutral => AppColors.ink2,
  };

  /// Soft background tint.
  Color get tint => switch (this) {
    Tone.good => const Color(0xFFE3F5EC),
    Tone.pending => const Color(0xFFFDF1DC),
    Tone.danger => const Color(0xFFFCE7E7),
    Tone.neutral => AppColors.muted,
  };
}
