import '../models/assignment_options.dart';
import '../models/observation_summary.dart';
import 'api_client.dart';

/// Creating and listing the options for observation tasks (an observer being
/// asked to observe one teacher's class by a due date).
class ObservationTaskService {
  ObservationTaskService._();

  static final ObservationTaskService instance = ObservationTaskService._();

  /// The Observations list. Every filter is optional; omitting all of them
  /// returns every observation task, newest first.
  Future<List<ObservationSummary>> list({
    String? search,
    String? branchId,
    ObservationStatus? status,
  }) async {
    final query = <String, String>{
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      'branchId': ?branchId,
      if (status != null) 'status': status.apiValue,
    };

    final path = Uri(path: '/observation-tasks', queryParameters: query.isEmpty ? null : query);
    final data = await ApiClient.instance.get(path.toString());

    return (data['observations'] as List<dynamic>? ?? const [])
        .map((e) => ObservationSummary.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<AssignmentOptions> fetchOptions() async {
    final data = await ApiClient.instance.get('/observation-tasks/options');
    return AssignmentOptions.fromJson(data);
  }

  /// [dueDate] must be an ISO `YYYY-MM-DD` date.
  Future<void> create({
    required String classAssignmentId,
    required String observerId,
    required String dueDate,
  }) async {
    await ApiClient.instance.post('/observation-tasks', {
      'classAssignmentId': classAssignmentId,
      'observerId': observerId,
      'dueDate': dueDate,
    });
  }

  /// Moves an existing assignment to another observer, to a new due date, or
  /// both. Send only what changed — anything omitted keeps its current value.
  Future<void> reassign(
    String taskId, {
    String? observerId,
    String? dueDate,
  }) async {
    await ApiClient.instance.patch('/observation-tasks/$taskId', {
      'observerId': ?observerId,
      'dueDate': ?dueDate,
    });
  }

  /// Cancels an assignment, along with the alerts raised for it. Refused by
  /// the backend once the observer has submitted their write-up.
  Future<void> remove(String taskId) async {
    await ApiClient.instance.delete('/observation-tasks/$taskId');
  }
}
