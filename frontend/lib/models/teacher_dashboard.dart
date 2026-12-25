import 'observation_summary.dart';

int _asInt(Object? value) =>
    value is int ? value : int.tryParse('${value ?? ''}') ?? 0;
class TeacherStats {
  const TeacherStats({
    required this.total,
    required this.pending,
    required this.reviewed,
  });

  final int total;
  final int pending;
  final int reviewed;

  factory TeacherStats.fromJson(Map<String, dynamic> json) => TeacherStats(
        total: _asInt(json['total']),
        pending: _asInt(json['pending']),
        reviewed: _asInt(json['reviewed']),
      );
}

class TeacherObservation {
  const TeacherObservation({
    required this.id,
    required this.observationId,
    required this.classAssignmentId,
    required this.observerName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.observationDate,
    required this.status,
    this.strengthsPreview,
    this.actionItemsPreview,
    this.latestComment,
  });

  /// `observation_tasks.id`, or null when the observer wrote this without a
  /// formal assignment. Identify the row by [observationId], which is always
  /// present — this is context, not a key.
  final String? id;
  final String observationId;

  final String classAssignmentId;
  final String observerName;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String observationDate;
  final ObservationStatus status;

  final String? strengthsPreview;
  final String? actionItemsPreview;
  final ObservationComment? latestComment;

  String get dateLabel => formatObservationDate(observationDate);

  factory TeacherObservation.fromJson(Map<String, dynamic> json) {
    final comment = json['latestComment'] as Map<String, dynamic>?;

    return TeacherObservation(
      // Null for a self-initiated observation — a hard cast here is what
      // crashed the teacher's screen once observers could write without an
      // assignment behind them.
      id: json['id'] as String?,
      observationId: json['observationId'] as String? ?? '',
      classAssignmentId: json['classAssignmentId'] as String? ?? '',
      observerName: json['observerName'] as String? ?? '',
      subject: json['subject'] as String? ?? '',
      gradeLevel: json['gradeLevel'] as String? ?? '',
      academicYear: json['academicYear'] as String? ?? '',
      observationDate: json['observationDate'] as String? ?? '',
      status: ObservationStatus.fromApiValue(json['status']),
      strengthsPreview: json['strengthsPreview'] as String?,
      actionItemsPreview: json['actionItemsPreview'] as String?,
      latestComment:
          comment == null ? null : ObservationComment.fromJson(comment),
    );
  }
}
class ObservationComment {
  const ObservationComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.createdAt,
    required this.content,
  });

  final String id;
  final String authorId;
  final String authorName;

  final String authorRole;
  final String createdAt;
  final String content;

  bool get isTeacher => authorRole == 'teacher';

  String get roleLabel {
    switch (authorRole) {
      case 'teacher':
        return 'Teacher Response';
      case 'supervisor':
        return 'Observer';
      default:
        return 'Coordinator';
    }
  }

  String get timeLabel {
    final parsed = DateTime.tryParse(createdAt);
    if (parsed == null) return createdAt;
    return formatObservationDate(parsed.toLocal().toIso8601String());
  }

  factory ObservationComment.fromJson(Map<String, dynamic> json) =>
      ObservationComment(
        id: json['id'] as String,
        authorId: json['authorId'] as String? ?? '',
        authorName: json['authorName'] as String? ?? '',
        authorRole: json['authorRole'] as String? ?? '',
        createdAt: json['createdAt'] as String? ?? '',
        content: json['content'] as String? ?? '',
      );
}

/// An observation opened from the list, with its write-up and its chain.
class TeacherObservationDetail {
  const TeacherObservationDetail({
    required this.observation,
    required this.teacherName,
    required this.campusName,
    required this.strengths,
    required this.areasForImprovement,
    required this.actionItems,
    required this.overallSummary,
    required this.acknowledgedAt,
    required this.comments,
  });

  final TeacherObservation observation;
  final String teacherName;
  final String campusName;
  final String? strengths;
  final String? areasForImprovement;
  final String? actionItems;
  final String? overallSummary;
  final String? acknowledgedAt;
  final List<ObservationComment> comments;

  String get id => observation.observationId;
  ObservationStatus get status => observation.status;

  bool get isAcknowledged => status == ObservationStatus.acknowledged;

  String get classLabel => '${observation.gradeLevel} — ${observation.subject}';

  factory TeacherObservationDetail.fromJson(Map<String, dynamic> json) =>
      TeacherObservationDetail(
        observation: TeacherObservation.fromJson(json),
        teacherName: json['teacherName'] as String? ?? '',
        campusName: json['campusName'] as String? ?? '',
        strengths: json['strengths'] as String?,
        areasForImprovement: json['areasForImprovement'] as String?,
        actionItems: json['actionItems'] as String?,
        overallSummary: json['overallSummary'] as String?,
        acknowledgedAt: json['acknowledgedAt'] as String?,
        comments: (json['comments'] as List<dynamic>? ?? const [])
            .map((e) => ObservationComment.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class TeacherSubject {
  const TeacherSubject({
    required this.id,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.observations,
    required this.lastObservationDate,
  });

  final String id;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final int observations;
  final String? lastObservationDate;

  String get observationsLabel => '$observations obs';

  String get lastObservationLabel {
    final date = lastObservationDate;
    return date == null ? 'No observations' : formatObservationDate(date);
  }

  factory TeacherSubject.fromJson(Map<String, dynamic> json) => TeacherSubject(
        id: json['id'] as String,
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        observations: _asInt(json['observations']),
        lastObservationDate: json['lastObservationDate'] as String?,
      );
}

class TeacherDashboardData {
  const TeacherDashboardData({
    required this.campusName,
    required this.gradeRange,
    required this.stats,
    required this.pendingReview,
    required this.subjects,
  });

  final String? campusName;
  final String? gradeRange;
  final TeacherStats stats;
  final List<TeacherObservation> pendingReview;
  final List<TeacherSubject> subjects;

  String get campusLabel {
    final campus = campusName;
    if (campus == null) return 'Classroom Observation';

    final range = gradeRange;
    if (range == null || campus.contains('(')) return campus;
    return '$campus ($range)';
  }

  factory TeacherDashboardData.fromJson(Map<String, dynamic> json) =>
      TeacherDashboardData(
        campusName: json['campusName'] as String?,
        gradeRange: json['gradeRange'] as String?,
        stats: TeacherStats.fromJson(
          json['stats'] as Map<String, dynamic>? ?? const <String, dynamic>{},
        ),
        pendingReview: (json['pendingReview'] as List<dynamic>? ?? const [])
            .map((e) => TeacherObservation.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        subjects: (json['subjects'] as List<dynamic>? ?? const [])
            .map((e) => TeacherSubject.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
