import 'user_role.dart';

class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    required this.branchId,
    required this.branchName,
    required this.profilePicture,
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final String role;
  final String? branchId;

  final String? branchName;
  final String? profilePicture;

  UserRole? get uiRole => UserRole.fromApiValue(role);

  String get campusLabel =>
      branchName ?? (role == 'coordinator' ? 'Both Campuses' : 'No campus assigned');

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        phone: json['phone'] as String?,
        role: json['role'] as String? ?? 'teacher',
        branchId: json['branchId'] as String?,
        branchName: json['branchName'] as String?,
        profilePicture: json['profilePicture'] as String?,
      );
}
