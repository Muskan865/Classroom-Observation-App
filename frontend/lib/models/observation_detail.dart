import 'observation_summary.dart';
import 'teacher_dashboard.dart' show ObservationComment;

// One shape for a comment, wherever it is read from — the chain is the same
// chain whichever side is reading it. Defined on the teacher side first and
// re-exported here, mirroring what the backend types do.
export 'teacher_dashboard.dart' show ObservationComment;

/// One observation with the task context the write-up screen renders around it.
///
/// Mirrors the backend's `ObservationDetail`. The four write-up fields are
/// nullable because a freshly started observation has none of them yet.
class ObservationDetail {
  const ObservationDetail({
    required this.id,
    required this.taskId,
    required this.classAssignmentId,
    required this.status,
    required this.observationDate,
    required this.dueDate,
    required this.assignedByName,
    required this.observerName,
    required this.isOwn,
    required this.teacherName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.campusName,
    required this.startedAt,
    required this.submittedAt,
    required this.acknowledgedAt,
    required this.strengths,
    required this.areasForImprovement,
    required this.actionItems,
    required this.overallSummary,
    required this.comments,
  });

  /// `observations.id`.
  final String id;

  /// `observation_tasks.id`, or null when self-initiated.
  final String? taskId;

  /// `class_assignments.id` — set either way.
  final String classAssignmentId;
  final ObservationStatus status;
  final String observationDate;

  /// The assignment's deadline; null for a self-initiated observation.
  final String? dueDate;

  /// The coordinator who raised the assignment. Null when self-initiated, and
  /// also for assignments made before the column existed.
  final String? assignedByName;

  /// Who wrote it — reading is campus-wide, so this may be a colleague.
  final String observerName;

  /// False when a colleague wrote it. Editing, submitting and deleting stay
  /// with the author however visible the write-up is.
  final bool isOwn;

  /// True when the observer raised this without an assignment.
  bool get selfInitiated => taskId == null;
  final String teacherName;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String campusName;
  final String? startedAt;
  final String? submittedAt;
  final String? acknowledgedAt;

  final String? strengths;
  final String? areasForImprovement;
  final String? actionItems;
  final String? overallSummary;

  /// The chain, oldest first. Always empty while this is a draft — a teacher
  /// cannot see it yet, so nobody can have replied.
  final List<ObservationComment> comments;

  /// True once the write-up has left the observer's hands.
  bool get hasWriteUp =>
      (strengths?.isNotEmpty ?? false) ||
      (areasForImprovement?.isNotEmpty ?? false) ||
      (actionItems?.isNotEmpty ?? false) ||
      (overallSummary?.isNotEmpty ?? false);

  /// "Grade 2 · English Literacy", or just the grade when there is no subject.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel · $subject';

  String get observationDateLabel => formatObservationDate(observationDate);

  /// Null for a self-initiated observation, which has no deadline to show.
  String? get dueDateLabel {
    final due = dueDate;
    return due == null ? null : formatObservationDate(due);
  }

  factory ObservationDetail.fromJson(Map<String, dynamic> json) =>
      ObservationDetail(
        id: json['id'] as String,
        taskId: json['taskId'] as String?,
        classAssignmentId: json['classAssignmentId'] as String? ?? '',
        status: ObservationStatus.fromApiValue(json['status']),
        observationDate: json['observationDate'] as String? ?? '',
        dueDate: json['dueDate'] as String?,
        assignedByName: json['assignedByName'] as String?,
        observerName: json['observerName'] as String? ?? '',
        // Absent means the server did not say, and the safe reading of "not
        // stated" is that it is not mine — that only ever hides controls.
        isOwn: json['isOwn'] as bool? ?? false,
        teacherName: json['teacherName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        campusName: json['campusName'] as String? ?? '',
        startedAt: json['startedAt'] as String?,
        submittedAt: json['submittedAt'] as String?,
        acknowledgedAt: json['acknowledgedAt'] as String?,
        strengths: json['strengths'] as String?,
        areasForImprovement: json['areasForImprovement'] as String?,
        actionItems: json['actionItems'] as String?,
        overallSummary: json['overallSummary'] as String?,
        comments: (json['comments'] as List<dynamic>? ?? const [])
            .map((e) => ObservationComment.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
