import 'package:flutter/material.dart';

enum ObservationStatus {
  notStarted(
    apiValue: 'not_started',
    label: 'Not started',
    tint: Color(0xFFEEF1F6),
    accent: Color(0xFF5A6478),
  ),
  draft(
    apiValue: 'draft',
    label: 'Draft',
    tint: Color(0xFFFDF3D9),
    accent: Color(0xFF9A7412),
  ),
  submitted(
    apiValue: 'submitted',
    label: 'Submitted',
    tint: Color(0xFFE9F0FF),
    accent: Color(0xFF2F5FD0),
  ),
  acknowledged(
    apiValue: 'acknowledged',
    label: 'Acknowledged',
    tint: Color(0xFFE7F7EF),
    accent: Color(0xFF1E7A4F),
  );

  const ObservationStatus({
    required this.apiValue,
    required this.label,
    required this.tint,
    required this.accent,
  });

  final String apiValue;
  final String label;
  final Color tint;
  final Color accent;

  static ObservationStatus fromApiValue(Object? value) {
    for (final status in ObservationStatus.values) {
      if (status.apiValue == value) return status;
    }
    return ObservationStatus.notStarted;
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Jun 18, 2026" — falls back to the raw value if it will not parse.
String formatObservationDate(String date) {
  final parsed = DateTime.tryParse(date);
  if (parsed == null) return date;
  return '${_months[parsed.month - 1]} ${parsed.day}, ${parsed.year}';
}

class ObservationSummary {
  const ObservationSummary({
    required this.id,
    required this.observationId,
    required this.teacherName,
    required this.observerName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.branchId,
    required this.branchName,
    required this.dueDate,
    required this.observationDate,
    required this.date,
    required this.status,
  });

  /// `observation_tasks.id`, or null when the observer raised the observation
  /// themselves. Never null at the same time as [observationId] — identify a
  /// row by whichever is set, not by this alone.
  final String? id;
  final String? observationId;
  final String teacherName;
  final String observerName;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String branchId;
  final String branchName;
  final String dueDate;
  final String? observationDate;

  final String date;
  final ObservationStatus status;

  String get dateLabel => formatObservationDate(date);

  String get dateCaption => observationDate == null ? 'Due' : 'Observed';

  /// "Grade 2 · English Literacy", or just the grade when there is no subject.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel · $subject';

  factory ObservationSummary.fromJson(Map<String, dynamic> json) =>
      ObservationSummary(
        // Null for a self-initiated observation — a hard cast here would fail
        // the same way the teacher's list did.
        id: json['id'] as String?,
        observationId: json['observationId'] as String?,
        teacherName: json['teacherName'] as String? ?? '',
        observerName: json['observerName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        branchId: json['branchId'] as String? ?? '',
        branchName: json['branchName'] as String? ?? '',
        dueDate: json['dueDate'] as String? ?? '',
        observationDate: json['observationDate'] as String?,
        date: json['date'] as String? ?? '',
        status: ObservationStatus.fromApiValue(json['status']),
      );
}
