import '../models/coordinator_dashboard.dart';
import 'api_client.dart';
import 'network_retry.dart';

/// Reads the coordinator's dashboard. Other roles get their own service.
class CoordinatorDashboardService {
  CoordinatorDashboardService._();

  static final CoordinatorDashboardService instance =
      CoordinatorDashboardService._();

  /// Both ride out a cold start. The screen's first load passes [onStatus] to
  /// show the wait in place of the content it is loading; a refresh leaves it
  /// null, and the wait shows as the app-wide "waking up" banner instead.
  Future<CoordinatorDashboardData> fetch({
    RetryStatusCallback? onStatus,
  }) async {
    final data = onStatus == null
        ? await ApiClient.instance.get('/dashboard/coordinator')
        : await withServerWakeRetry(
            () => ApiClient.instance.get('/dashboard/coordinator', retry: false),
            onStatus: onStatus,
          );
    return CoordinatorDashboardData.fromJson(data);
  }
}
