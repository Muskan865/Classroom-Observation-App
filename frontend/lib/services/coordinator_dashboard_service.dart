import '../models/coordinator_dashboard.dart';
import 'api_client.dart';
import 'network_retry.dart';

/// Reads the coordinator's dashboard. Other roles get their own service.
class CoordinatorDashboardService {
  CoordinatorDashboardService._();

  static final CoordinatorDashboardService instance =
      CoordinatorDashboardService._();

  /// [onStatus] is passed only by the screen's first load, where the free
  /// tier may still be asleep; it both reports progress and opts this call
  /// into the cold-start retry. Refreshes and lookups leave it null and keep
  /// failing fast — the user is already looking at data, so a long silent
  /// wait is worse than an error they can retry.
  Future<CoordinatorDashboardData> fetch({
    RetryStatusCallback? onStatus,
  }) async {
    final data = await withServerWakeRetry(
      () => ApiClient.instance.get('/dashboard/coordinator'),
      onStatus: onStatus,
      maxAttempts: onStatus == null ? 1 : kMaxAttempts,
    );
    return CoordinatorDashboardData.fromJson(data);
  }
}
