/// One run of the recording service, from start to stop. [stop] is null
/// while it runs, or if the phone killed it without warning.
class Session {
  const Session({required this.start, this.stop, this.bySystem = false});

  final DateTime start;
  final DateTime? stop;

  /// Android restarted it (after a reboot or a kill), not the user.
  final bool bySystem;
}

/// Where a question was understood.
enum AskSource {
  /// By the parser on the phone.
  local,

  /// By the SawAI server.
  online,

  /// Sent, but the server didn't answer, so the phone's parser did.
  fallback,
}

/// A question asked in study mode. Only the redacted text is kept, the same
/// text the server would see.
class AskRecord {
  const AskRecord({
    this.id = 0,
    required this.at,
    required this.redacted,
    required this.ask,
    required this.source,
    this.helped,
    this.took,
  });

  final int id;
  final DateTime at;
  final String redacted;

  /// The question type it was understood as (an `Ask` name).
  final String ask;
  final AskSource source;

  /// "Did this answer your question?" Null until answered.
  final bool? helped;

  /// From asking to having the answer. Null for questions from before this
  /// was kept.
  final Duration? took;
}
