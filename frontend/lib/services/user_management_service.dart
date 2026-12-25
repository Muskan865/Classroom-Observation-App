import '../models/managed_user.dart';
import 'api_client.dart';

/// Coordinator-only staff administration, backed by `/api/users`.
class UserManagementService {
  UserManagementService._();

  static final UserManagementService instance = UserManagementService._();

  /// [role] is the backend value: `teacher`, `supervisor` or `coordinator`.
  /// Deactivated accounts are left out unless [includeInactive] is set.
  Future<List<ManagedUser>> list(String role, {bool includeInactive = false}) async {
    final data = await ApiClient.instance.get(
      '/users?role=$role${includeInactive ? '&includeInactive=true' : ''}',
    );
    return (data['users'] as List<dynamic>? ?? const [])
        .map((e) => ManagedUser.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// Every class a campus offers, with nothing ticked — for picking a new
  /// teacher's load before the account exists.
  Future<List<TeacherClass>> campusClasses(String branchId) async {
    final data = await ApiClient.instance.get('/branches/$branchId/classes');
    return (data['classes'] as List<dynamic>? ?? const [])
        .map((e) => TeacherClass.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<Branch>> branches() async {
    final data = await ApiClient.instance.get('/branches');
    return (data['branches'] as List<dynamic>? ?? const [])
        .map((e) => Branch.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> create({
    required String name,
    required String email,
    required String password,
    required String role,
    String? phone,
    String? branchId,
    List<String>? classIds,
  }) {
    return ApiClient.instance.post('/users', {
      'name': name,
      'email': email,
      'password': password,
      'role': role,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      'branchId': ?branchId,
      // Required for a teacher: the backend refuses to create one with none.
      'classIds': ?classIds,
    });
  }

  /// Only the supplied fields are changed.
  Future<void> update(
    String id, {
    String? name,
    String? email,
    String? phone,
    String? password,
    String? role,
    String? branchId,
    bool? isActive,
    List<String>? classIds,
  }) {
    return ApiClient.instance.patch('/users/$id', {
      'name': ?name,
      'email': ?email,
      'phone': ?phone,
      if (password != null && password.isNotEmpty) 'password': password,
      'role': ?role,
      'branchId': ?branchId,
      'isActive': ?isActive,
      'classIds': ?classIds,
    });
  }

  /// Every class at the teacher's campus, each flagged with whether they hold
  /// it. Coordinator-only, and only teachers have classes.
  Future<List<TeacherClass>> classesFor(String teacherId) async {
    final data = await ApiClient.instance.get('/users/$teacherId/classes');
    return (data['classes'] as List<dynamic>? ?? const [])
        .map((e) => TeacherClass.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// Replaces the teacher's classes with exactly [classIds]. Dropped classes
  /// are retired rather than deleted, so observation history survives.
  Future<void> setClasses(String teacherId, List<String> classIds) {
    return ApiClient.instance.put('/users/$teacherId/classes', {
      'classIds': classIds,
    });
  }

  /// Removes the account, or deactivates it when observation records
  /// reference the user. Returns the backend's explanation either way.
  Future<String> remove(String id) async {
    final data = await ApiClient.instance.delete('/users/$id');
    return data['message'] as String? ?? 'User removed';
  }
}
