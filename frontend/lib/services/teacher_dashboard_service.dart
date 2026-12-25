import '../models/observation_summary.dart';
import '../models/teacher_dashboard.dart';
import 'api_client.dart';
import 'network_retry.dart';
class TeacherDashboardService {
  TeacherDashboardService._();

  static final TeacherDashboardService instance = TeacherDashboardService._();

  /// [onStatus] is passed only by the screen's first load, where the free
  /// tier may still be asleep; it both reports progress and opts this call
  /// into the cold-start retry. Refreshes and lookups leave it null and keep
  /// failing fast — the user is already looking at data, so a long silent
  /// wait is worse than an error they can retry.
  Future<TeacherDashboardData> fetch({RetryStatusCallback? onStatus}) async {
    final data = await withServerWakeRetry(
      () => ApiClient.instance.get('/dashboard/teacher'),
      onStatus: onStatus,
      maxAttempts: onStatus == null ? 1 : kMaxAttempts,
    );
    return TeacherDashboardData.fromJson(data);
  }

  Future<List<TeacherObservation>> observations({
    ObservationStatus? status,
    String? classAssignmentId,
  }) async {
    final params = <String, String>{
      if (status != null) 'status': status.apiValue,
      'classAssignmentId': ?classAssignmentId,
    };
    final query = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';

    final data = await ApiClient.instance.get(
      '/dashboard/teacher/observations$query',
    );

    return (data['observations'] as List<dynamic>? ?? const [])
        .map((e) => TeacherObservation.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<TeacherObservationDetail> detail(String observationId) async {
    final data = await ApiClient.instance.get(
      '/dashboard/teacher/observations/$observationId',
    );
    return _readDetail(data);
  }

  Future<ObservationComment> comment(
    String observationId,
    String content,
  ) async {
    final data = await ApiClient.instance.post(
      '/dashboard/teacher/observations/$observationId/comments',
      {'content': content},
    );

    return ObservationComment.fromJson(
      data['comment'] as Map<String, dynamic>? ?? const <String, dynamic>{},
    );
  }

  Future<TeacherObservationDetail> acknowledge(
    String observationId, {
    String? response,
  }) async {
    final data = await ApiClient.instance.post(
      '/dashboard/teacher/observations/$observationId/acknowledge',
      {if (response != null && response.trim().isNotEmpty) 'response': response},
    );
    return _readDetail(data);
  }

  TeacherObservationDetail _readDetail(Map<String, dynamic> data) =>
      TeacherObservationDetail.fromJson(
        data['observation'] as Map<String, dynamic>? ??
            const <String, dynamic>{},
      );
}
