import 'package:cloud_firestore/cloud_firestore.dart';

/// Outcome of a Pomodoro study session.
enum FocusSessionStatus { completed, broken }

/// Completed or quit-early Pomodoro study session log.
///
/// Matches PRD section 7:
/// `users/{uid}/sessions/{id}: { subject, focusMin, breakMin, cycles, startedAt, status: completed|broken, focusMinutesDone }`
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
      'startedAt': Timestamp.fromDate(startedAt),
      'status': status.name,
      'focusMinutesDone': focusMinutesDone,
    };
  }

  factory FocusSession.fromMap(String id, Map<String, dynamic> map) {
    final rawStarted = map['startedAt'];
    DateTime startedAt;
    if (rawStarted is Timestamp) {
      startedAt = rawStarted.toDate();
    } else if (rawStarted is DateTime) {
      startedAt = rawStarted;
    } else if (rawStarted is int) {
      startedAt = DateTime.fromMillisecondsSinceEpoch(rawStarted);
    } else if (rawStarted is String) {
      startedAt = DateTime.tryParse(rawStarted) ?? DateTime.now();
    } else {
      startedAt = DateTime.now();
    }

    final rawStatus = (map['status'] as String?) ?? 'completed';
    final status = rawStatus == FocusSessionStatus.broken.name
        ? FocusSessionStatus.broken
        : FocusSessionStatus.completed;

    return FocusSession(
      id: id,
      subject: (map['subject'] as String?) ?? '',
      focusMin: (map['focusMin'] as num?)?.toInt() ?? 25,
      breakMin: (map['breakMin'] as num?)?.toInt() ?? 5,
      cycles: (map['cycles'] as num?)?.toInt() ?? 4,
      startedAt: startedAt,
      status: status,
      focusMinutesDone: (map['focusMinutesDone'] as num?)?.toInt() ?? 0,
    );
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
