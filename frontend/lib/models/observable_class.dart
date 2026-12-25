import 'observation_summary.dart';

/// A class this observer may write a self-initiated observation against —
/// every active posting on their campus, whether or not one was assigned.
class ObservableClass {
  const ObservableClass({
    required this.id,
    required this.teacherName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.openTaskId,
    required this.dueDate,
  });

  /// `class_assignments.id`.
  final String id;
  final String teacherName;
  final String subject;
  final String gradeLevel;
  final String academicYear;

  /// An assignment for this class that nobody has written up yet.
  ///
  /// When it is set, starting from it keeps the assignment and the write-up
  /// joined rather than leaving the task looking untouched beside a separate
  /// self-initiated observation.
  final String? openTaskId;

  /// The open task's deadline, when there is one.
  final String? dueDate;

  bool get hasOpenTask => openTaskId != null;

  /// "Grade 2 · English Literacy", or just the grade when there is no subject.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel · $subject';

  String? get dueLabel {
    final due = dueDate;
    return due == null ? null : formatObservationDate(due);
  }

  factory ObservableClass.fromJson(Map<String, dynamic> json) => ObservableClass(
        id: json['id'] as String,
        teacherName: json['teacherName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        openTaskId: json['openTaskId'] as String?,
        dueDate: json['dueDate'] as String?,
      );
}
