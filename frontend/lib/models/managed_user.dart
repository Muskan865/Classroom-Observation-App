import 'user_role.dart';

class Branch {
  const Branch({required this.id, required this.name});

  final String id;
  final String name;

  String get shortName {
    final withoutSuffix = name.split(' Campus').first.trim();
    return withoutSuffix.isEmpty ? name : withoutSuffix;
  }

  factory Branch.fromJson(Map<String, dynamic> json) => Branch(
        id: json['id'] as String,
        name: json['name'] as String? ?? 'Campus',
      );
}

/// One class at a teacher's campus, and whether they currently hold it.
class TeacherClass {
  const TeacherClass({
    required this.id,
    required this.gradeLevel,
    required this.academicYear,
    required this.subject,
    required this.assigned,
  });

  /// `classes.id` — what is sent back to assign or drop it.
  final String id;
  final String gradeLevel;
  final String academicYear;
  final String subject;
  final bool assigned;

  factory TeacherClass.fromJson(Map<String, dynamic> json) => TeacherClass(
        id: json['id'] as String,
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        assigned: json['assigned'] as bool? ?? false,
      );
}

class ManagedUser {
  const ManagedUser({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.branchId,
    required this.branchName,
    required this.isActive,
    required this.classes,
    required this.observationCount,
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final String? branchId;
  final String? branchName;
  final bool isActive;

  /// Grade levels a teacher currently teaches; empty for other roles.
  final List<String> classes;
  final int observationCount;

  UserRole? get uiRole => UserRole.fromApiValue(role);

  /// "Gr 2 · Early Years" — the line under the name in the user list.
  String get subtitle {
    final campus = branchName == null
        ? null
        : Branch(id: branchId ?? '', name: branchName!).shortName;

    final grades = classes.map(_abbreviateGrade).join(', ');

    final parts = [
      if (grades.isNotEmpty) grades,
      if (campus != null) campus else if (role == 'coordinator') 'All campuses',
    ];

    return parts.isEmpty ? 'No campus assigned' : parts.join(' · ');
  }

  static String _abbreviateGrade(String grade) =>
      grade.replaceAll(RegExp(r'^Grade\s+', caseSensitive: false), 'Gr ');

  factory ManagedUser.fromJson(Map<String, dynamic> json) => ManagedUser(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        phone: json['phone'] as String?,
        role: json['role'] as String? ?? 'teacher',
        branchId: json['branchId'] as String?,
        branchName: json['branchName'] as String?,
        isActive: json['isActive'] as bool? ?? true,
        classes: (json['classes'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(growable: false),
        observationCount: json['observationCount'] as int? ?? 0,
      );
}
