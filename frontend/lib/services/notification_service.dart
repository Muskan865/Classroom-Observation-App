import '../models/app_notification.dart';
import 'api_client.dart';

/// The signed-in user's own alert feed.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  Future<NotificationFeed> fetch() async {
    final data = await ApiClient.instance.get('/notifications');
    return NotificationFeed.fromJson(data);
  }

  Future<void> markRead(String id) =>
      ApiClient.instance.patch('/notifications/$id/read', const {});

  Future<void> markAllRead() =>
      ApiClient.instance.patch('/notifications/read-all', const {});
}
