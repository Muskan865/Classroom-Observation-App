/// The three roles a user can hold.
///
/// Nobody picks one: a role is read off the signed-in user's record. This is
/// only how the app labels one it has been told about — hence no colours or
/// blurbs, which went with the sign-in role picker.
///
/// [apiValue] is what the backend stores — note that the UI's "Observer" is
/// the backend's `supervisor`; the enum names follow the backend, the labels
/// follow the product wording.
enum UserRole {
  supervisor(apiValue: 'supervisor', label: 'Observer'),
  teacher(apiValue: 'teacher', label: 'Teacher'),
  coordinator(apiValue: 'coordinator', label: 'Coordinator');

  const UserRole({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  /// Maps a role string coming back from the backend onto a UI role.
  static UserRole? fromApiValue(String? value) {
    for (final role in UserRole.values) {
      if (role.apiValue == value) return role;
    }
    return null;
  }
}
