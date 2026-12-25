import '../models/observer_dashboard.dart';
import 'api_client.dart';
import 'network_retry.dart';

/// Reads the signed-in observer's dashboard. The backend scopes every response
/// to `req.user`, so nothing here identifies which observer is asking.
class ObserverDashboardService {
  ObserverDashboardService._();

  static final ObserverDashboardService instance = ObserverDashboardService._();

  /// Both ride out a cold start. The screen's first load passes [onStatus] to
  /// show the wait in place of the content it is loading; a refresh leaves it
  /// null, and the wait shows as the app-wide "waking up" banner instead.
  Future<ObserverDashboardData> fetch({RetryStatusCallback? onStatus}) async {
    final data = onStatus == null
        ? await ApiClient.instance.get('/dashboard/observer')
        : await withServerWakeRetry(
            () => ApiClient.instance.get('/dashboard/observer', retry: false),
            onStatus: onStatus,
          );
    return ObserverDashboardData.fromJson(data);
  }
}
