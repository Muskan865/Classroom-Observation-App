import '../models/observer_dashboard.dart';
import 'api_client.dart';
import 'network_retry.dart';

/// Reads the signed-in observer's dashboard. The backend scopes every response
/// to `req.user`, so nothing here identifies which observer is asking.
class ObserverDashboardService {
  ObserverDashboardService._();

  static final ObserverDashboardService instance = ObserverDashboardService._();

  /// [onStatus] is passed only by the screen's first load, where the free
  /// tier may still be asleep; it both reports progress and opts this call
  /// into the cold-start retry. Refreshes and lookups leave it null and keep
  /// failing fast — the user is already looking at data, so a long silent
  /// wait is worse than an error they can retry.
  Future<ObserverDashboardData> fetch({RetryStatusCallback? onStatus}) async {
    final data = await withServerWakeRetry(
      () => ApiClient.instance.get('/dashboard/observer'),
      onStatus: onStatus,
      maxAttempts: onStatus == null ? 1 : kMaxAttempts,
    );
    return ObserverDashboardData.fromJson(data);
  }
}
