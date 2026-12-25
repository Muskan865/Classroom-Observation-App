import 'observation_summary.dart';

int _asInt(Object? value) =>
    value is int ? value : int.tryParse('${value ?? ''}') ?? 0;

class CoordinatorStats {
  const CoordinatorStats({
    required this.teachers,
    required this.observers,
    required this.observations,
    required this.pending,
  });

  final int teachers;
  final int observers;
  final int observations;
  final int pending;

  factory CoordinatorStats.fromJson(Map<String, dynamic> json) =>
      CoordinatorStats(
        teachers: _asInt(json['teachers']),
        observers: _asInt(json['observers']),
        observations: _asInt(json['observations']),
        pending: _asInt(json['pending']),
      );
}

class ObservationCounts {
  const ObservationCounts({
    required this.total,
    required this.completed,
    required this.pending,
  });

  final int total;
  final int completed;
  final int pending;

  double get progress => total == 0 ? 0 : completed / total;

  factory ObservationCounts.fromJson(Map<String, dynamic> json) =>
      ObservationCounts(
        total: _asInt(json['total']),
        completed: _asInt(json['completed']),
        pending: _asInt(json['pending']),
      );
}

class ObserverAssignment {
  const ObserverAssignment({
    required this.id,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.observationId,
    required this.teacherName,
    required this.observerId,
    required this.observerName,
    required this.dueDate,
    required this.hasDraft,
    required this.status,
  });

  /// `observation_tasks.id`, or null when the observer raised the observation
  /// themselves. Never null at the same time as [observationId].
  final String? id;

  /// `observations.id`, or null while nothing has been written.
  final String? observationId;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String teacherName;

  /// Who currently holds the assignment — what the reassign form starts from.
  final String observerId;
  final String observerName;

  /// Null for a self-initiated observation, which answers no assignment.
  final String? dueDate;

  /// The observer has an unfinished write-up. Never shown as a status — it only
  /// warns before an action that would discard their notes.
  final bool hasDraft;

  final ObservationStatus status;

  /// True when there is no assignment behind this row.
  bool get selfInitiated => id == null;

  /// "Grade 2 · English Literacy", or just the grade when there is no subject.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel · $subject';

  factory ObserverAssignment.fromJson(Map<String, dynamic> json) =>
      ObserverAssignment(
        // Null for a self-initiated observation — a hard cast here would have
        // been the third crash of this shape.
        id: json['id'] as String?,
        observationId: json['observationId'] as String?,
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        teacherName: json['teacherName'] as String? ?? '',
        observerId: json['observerId'] as String? ?? '',
        observerName: json['observerName'] as String? ?? '',
        dueDate: json['dueDate'] as String?,
        hasDraft: json['hasDraft'] as bool? ?? false,
        status: ObservationStatus.fromApiValue(json['status']),
      );
}

class CampusOverview {
  const CampusOverview({
    required this.id,
    required this.name,
    required this.gradeRange,
    required this.teachers,
    required this.observers,
    required this.observations,
    required this.assignments,
  });

  final String id;
  final String name;

  final String? gradeRange;
  final int teachers;
  final int observers;
  final ObservationCounts observations;
  final List<ObserverAssignment> assignments;

  bool get hasPending => observations.pending > 0;

  String get statusLabel {
    if (observations.total == 0) return 'No observations';
    if (observations.pending == 0) return 'All clear';
    return '${observations.pending} pending';
  }

  factory CampusOverview.fromJson(Map<String, dynamic> json) => CampusOverview(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Campus',
        gradeRange: json['gradeRange'] as String?,
        teachers: _asInt(json['teachers']),
        observers: _asInt(json['observers']),
        observations: ObservationCounts.fromJson(
          json['observations'] as Map<String, dynamic>? ??
              const <String, dynamic>{},
        ),
        assignments: (json['assignments'] as List<dynamic>? ?? const [])
            .map((e) => ObserverAssignment.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class CoordinatorDashboardData {
  const CoordinatorDashboardData({
    required this.stats,
    required this.campuses,
  });

  final CoordinatorStats stats;
  final List<CampusOverview> campuses;

  factory CoordinatorDashboardData.fromJson(Map<String, dynamic> json) =>
      CoordinatorDashboardData(
        stats: CoordinatorStats.fromJson(
          json['stats'] as Map<String, dynamic>? ?? const <String, dynamic>{},
        ),
        campuses: (json['campuses'] as List<dynamic>? ?? const [])
            .map((e) => CampusOverview.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
