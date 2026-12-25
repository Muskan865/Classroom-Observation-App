import 'observation_summary.dart';

int _asInt(Object? value) =>
    value is int ? value : int.tryParse('${value ?? ''}') ?? 0;

/// One entry in a class's observation history.
///
/// Only observations that exist appear here — a task nobody has written up has
/// no history to show, which is why an untouched class comes back empty rather
/// than with a placeholder row.
class ObserverClassObservation {
  const ObserverClassObservation({
    required this.id,
    required this.taskId,
    required this.status,
    required this.observationDate,
    required this.dueDate,
    required this.assignedByName,
    required this.observerName,
    required this.isOwn,
    required this.submittedAt,
    required this.acknowledgedAt,
    required this.strengths,
    required this.areasForImprovement,
    required this.actionItems,
    required this.overallSummary,
    required this.commentCount,
  });

  /// `observations.id`.
  final String id;

  /// `observation_tasks.id`, or null when self-initiated.
  final String? taskId;
  final ObservationStatus status;
  final String observationDate;

  /// The assignment's deadline; null for a self-initiated observation.
  final String? dueDate;

  /// The coordinator who raised the assignment, when there was one.
  final String? assignedByName;

  /// Who wrote it — a class's history spans every observer on the campus.
  final String observerName;

  /// False when a colleague wrote it, which is what hides the write controls.
  final bool isOwn;
  final String? submittedAt;
  final String? acknowledgedAt;

  final String? strengths;
  final String? areasForImprovement;
  final String? actionItems;
  final String? overallSummary;
  final int commentCount;

  String get dateLabel => formatObservationDate(observationDate);

  /// The first written section, for the one-line preview on a list row.
  String? get preview {
    for (final section in [
      strengths,
      overallSummary,
      areasForImprovement,
      actionItems,
    ]) {
      if (section != null && section.trim().isNotEmpty) return section.trim();
    }
    return null;
  }

  factory ObserverClassObservation.fromJson(Map<String, dynamic> json) =>
      ObserverClassObservation(
        id: json['id'] as String,
        taskId: json['taskId'] as String?,
        status: ObservationStatus.fromApiValue(json['status']),
        observationDate: json['observationDate'] as String? ?? '',
        dueDate: json['dueDate'] as String?,
        assignedByName: json['assignedByName'] as String?,
        observerName: json['observerName'] as String? ?? '',
        isOwn: json['isOwn'] as bool? ?? false,
        submittedAt: json['submittedAt'] as String?,
        acknowledgedAt: json['acknowledgedAt'] as String?,
        strengths: json['strengths'] as String?,
        areasForImprovement: json['areasForImprovement'] as String?,
        actionItems: json['actionItems'] as String?,
        overallSummary: json['overallSummary'] as String?,
        commentCount: _asInt(json['commentCount']),
      );
}

/// Every observation this observer has written for one class posting.
class ObserverClassHistory {
  const ObserverClassHistory({
    required this.classAssignmentId,
    required this.teacherName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.campusName,
    required this.observations,
  });

  /// `class_assignments.id`.
  final String classAssignmentId;
  final String teacherName;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String campusName;

  /// Newest first.
  final List<ObserverClassObservation> observations;

  /// "Grade 2 — English Literacy", the history screen's title.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel — $subject';

  factory ObserverClassHistory.fromJson(Map<String, dynamic> json) =>
      ObserverClassHistory(
        classAssignmentId: json['classAssignmentId'] as String? ?? '',
        teacherName: json['teacherName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        campusName: json['campusName'] as String? ?? '',
        observations: (json['observations'] as List<dynamic>? ?? const [])
            .map((e) =>
                ObserverClassObservation.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
