class AssignmentOptionObserver {
  const AssignmentOptionObserver({required this.id, required this.name});

  final String id;
  final String name;

  factory AssignmentOptionObserver.fromJson(Map<String, dynamic> json) =>
      AssignmentOptionObserver(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
      );
}

class AssignmentOptionClass {
  const AssignmentOptionClass({
    required this.id,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.teacherName,
  });

  final String id;
  final String subject;
  final String gradeLevel;
  final String academicYear;
  final String teacherName;

  String get label => subject.isEmpty
      ? '$gradeLevel — $teacherName'
      : '$gradeLevel · $subject — $teacherName';

  factory AssignmentOptionClass.fromJson(Map<String, dynamic> json) =>
      AssignmentOptionClass(
        id: json['id'] as String,
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        teacherName: json['teacherName'] as String? ?? '',
      );
}

class CampusAssignmentOptions {
  const CampusAssignmentOptions({
    required this.id,
    required this.name,
    required this.observers,
    required this.classAssignments,
  });

  final String id;
  final String name;
  final List<AssignmentOptionObserver> observers;
  final List<AssignmentOptionClass> classAssignments;

  bool get isAssignable => observers.isNotEmpty && classAssignments.isNotEmpty;

  factory CampusAssignmentOptions.fromJson(Map<String, dynamic> json) =>
      CampusAssignmentOptions(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Campus',
        observers: (json['observers'] as List<dynamic>? ?? const [])
            .map((e) =>
                AssignmentOptionObserver.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        classAssignments:
            (json['classAssignments'] as List<dynamic>? ?? const [])
                .map((e) =>
                    AssignmentOptionClass.fromJson(e as Map<String, dynamic>))
                .toList(growable: false),
      );
}

class AssignmentOptions {
  const AssignmentOptions({required this.campuses});

  final List<CampusAssignmentOptions> campuses;

  factory AssignmentOptions.fromJson(Map<String, dynamic> json) =>
      AssignmentOptions(
        campuses: (json['campuses'] as List<dynamic>? ?? const [])
            .map((e) =>
                CampusAssignmentOptions.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
