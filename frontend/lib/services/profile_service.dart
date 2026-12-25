import '../models/user_profile.dart';
import 'api_client.dart';

/// The signed-in user's own account. Role, campus and password are not
/// editable here — those belong to the coordinator's user management screen.
class ProfileService {
  ProfileService._();

  static final ProfileService instance = ProfileService._();

  Future<UserProfile> fetch() async {
    final data = await ApiClient.instance.get('/profile');
    return UserProfile.fromJson(data['profile'] as Map<String, dynamic>);
  }

  Future<UserProfile> update({
    String? name,
    String? email,
    String? phone,
  }) async {
    final data = await ApiClient.instance.patch('/profile', {
      'name': ?name,
      'email': ?email,
      'phone': ?phone,
    });
    return UserProfile.fromJson(data['profile'] as Map<String, dynamic>);
  }
}
