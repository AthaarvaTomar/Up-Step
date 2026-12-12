/// Outcome of a Pomodoro study session.
enum FocusSessionStatus { completed, broken }

/// Completed or quit-early Pomodoro study session log.
///
/// Stored remotely in Supabase `public.sessions` (`(user_id, id)` PK).
class FocusSession {
  const FocusSession({
    required this.id,
    required this.subject,
    required this.focusMin,
    required this.breakMin,
    required this.cycles,
    required this.startedAt,
    required this.status,
    required this.focusMinutesDone,
  });

  final String id;
  final String subject;
  final int focusMin;
  final int breakMin;
  final int cycles;
  final DateTime startedAt;
  final FocusSessionStatus status;
  final int focusMinutesDone;

  /// Local calendar date (`yyyy-MM-dd`) under which this session is logged.
  ///
  /// Midnight-crossing sessions always log under [startedAt]'s date (PRD 4.3).
  String get startedDateKey {
    final local = startedAt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'subject': subject,
      'focusMin': focusMin,
      'breakMin': breakMin,
      'cycles': cycles,
      'startedAt': startedAt.toUtc().toIso8601String(),
      'status': status.name,
      'focusMinutesDone': focusMinutesDone,
    };
  }

  factory FocusSession.fromMap(String id, Map<String, dynamic> map) {
    return FocusSession(
      id: id,
      subject: (map['subject'] as String?) ?? '',
      focusMin: (map['focusMin'] as num?)?.toInt() ?? 25,
      breakMin: (map['breakMin'] as num?)?.toInt() ?? 5,
      cycles: (map['cycles'] as num?)?.toInt() ?? 4,
      startedAt: _parseStartedAt(map['startedAt']),
      status: _parseStatus(map['status']),
      focusMinutesDone: (map['focusMinutesDone'] as num?)?.toInt() ?? 0,
    );
  }

  /// Serializes this session as a Supabase `public.sessions` Postgres row.
  Map<String, dynamic> toRow(String userId) {
    return <String, dynamic>{
      'id': id,
      'user_id': userId,
      'subject': subject,
      'focus_min': focusMin,
      'break_min': breakMin,
      'cycles': cycles,
      'started_at': startedAt.toUtc().toIso8601String(),
      'status': status.name,
      'focus_minutes_done': focusMinutesDone,
    };
  }

  /// Creates a [FocusSession] from a Supabase `public.sessions` Postgres row.
  factory FocusSession.fromRow(Map<String, dynamic> row) {
    return FocusSession(
      id: (row['id'] as String?) ?? '',
      subject: (row['subject'] as String?) ?? '',
      focusMin: (row['focus_min'] as num?)?.toInt() ?? 25,
      breakMin: (row['break_min'] as num?)?.toInt() ?? 5,
      cycles: (row['cycles'] as num?)?.toInt() ?? 4,
      startedAt: _parseStartedAt(row['started_at']),
      status: _parseStatus(row['status']),
      focusMinutesDone: (row['focus_minutes_done'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime _parseStartedAt(Object? rawStarted) {
    if (rawStarted is DateTime) {
      return rawStarted;
    }
    if (rawStarted is int) {
      return DateTime.fromMillisecondsSinceEpoch(rawStarted);
    }
    if (rawStarted is String) {
      return DateTime.tryParse(rawStarted)?.toLocal() ?? DateTime.now();
    }
    return DateTime.now();
  }

  static FocusSessionStatus _parseStatus(Object? rawStatus) {
    return rawStatus == FocusSessionStatus.broken.name
        ? FocusSessionStatus.broken
        : FocusSessionStatus.completed;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is FocusSession &&
            other.id == id &&
            other.subject == subject &&
            other.focusMin == focusMin &&
            other.breakMin == breakMin &&
            other.cycles == cycles &&
            other.startedAt == startedAt &&
            other.status == status &&
            other.focusMinutesDone == focusMinutesDone;
  }

  @override
  int get hashCode => Object.hash(
    id,
    subject,
    focusMin,
    breakMin,
    cycles,
    startedAt,
    status,
    focusMinutesDone,
  );
}
