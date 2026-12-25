import 'poi.dart';

/// What the driver told SawAI about where they like to stop. It stays on the
/// phone: the lists are the same for everyone, and the ranking happens here.
class StopPrefs {
  const StopPrefs({this.student = false, this.budget, this.foods = const {}});

  static const none = StopPrefs();

  /// Student offers count.
  final bool student;

  /// The most they want to spend at a stop, in dollars. Null for no limit.
  final double? budget;

  /// Kinds of food they like. Empty for any.
  final Set<Food> foods;
}
