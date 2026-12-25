import '../models/observation_detail.dart';
import '../models/observer_class_history.dart';
import 'api_client.dart';

/// The observer's write side: start a write-up, read it back, save a draft and
/// submit. Every route is scoped to `req.user` on the backend, so nothing here
/// identifies which observer is asking — a task belonging to someone else comes
/// back as a 404 rather than a 403.
class ObservationService {
  ObservationService._();

  static final ObservationService instance = ObservationService._();

  /// Creates the write-up for [taskId], with whatever has been typed so far.
  ///
  /// Called on the first save rather than when the form opens, so browsing
  /// into a task and back out leaves nothing behind. Passing the content here
  /// means one call does the work of a create plus an edit. The backend
  /// answers 409 if a write-up already exists for the task.
  /// Exactly one of [taskId] and [classAssignmentId] is sent: a task when the
  /// observer is answering an assignment, a class when they raised the
  /// observation themselves.
  Future<ObservationDetail> start({
    String? taskId,
    String? classAssignmentId,
    String? strengths,
    String? areasForImprovement,
    String? actionItems,
    String? overallSummary,
  }) async {
    final data = await ApiClient.instance.post(
      '/observations',
      {
        'taskId': ?taskId,
        'classAssignmentId': ?classAssignmentId,
        ..._writeUp(
          strengths: strengths,
          areasForImprovement: areasForImprovement,
          actionItems: actionItems,
          overallSummary: overallSummary,
        ),
      },
    );
    return _read(data);
  }

  /// One observation with its write-up and the teacher's comment chain.
  Future<ObservationDetail> detail(String observationId) async {
    final data = await ApiClient.instance.get('/observations/$observationId');
    return _read(data);
  }

  /// Every observation written for one class posting, newest first.
  ///
  /// [classAssignmentId] is `ObserverTask.classAssignmentId` — the teacher's
  /// posting, not the task, because several tasks can share one posting and
  /// the history spans all of them.
  Future<ObserverClassHistory> classHistory(String classAssignmentId) async {
    final data =
        await ApiClient.instance.get('/observations/class/$classAssignmentId');
    return ObserverClassHistory.fromJson(data);
  }

  /// Removes the observation for good, whatever state it is in.
  ///
  /// An assignment behind it is left alone and simply reads as not-started
  /// again. Returns that task's id when there was one.
  Future<String?> delete(String observationId) async {
    final data = await ApiClient.instance.delete('/observations/$observationId');
    return data['taskId'] as String?;
  }

  /// Saves the write-up without submitting. Draft only — the backend answers
  /// 409 once the observation has been submitted.
  ///
  /// Only non-null arguments are sent, so a caller can save one field without
  /// clearing the rest. Passing an empty string clears that section, which is
  /// what an emptied text box should do.
  Future<ObservationDetail> saveDraft(
    String observationId, {
    String? strengths,
    String? areasForImprovement,
    String? actionItems,
    String? overallSummary,
  }) async {
    final data = await ApiClient.instance.patch(
      '/observations/$observationId',
      _writeUp(
        strengths: strengths,
        areasForImprovement: areasForImprovement,
        actionItems: actionItems,
        overallSummary: overallSummary,
      ),
    );
    return _read(data);
  }

  /// Saves any final edits and submits, in one call — so a last change cannot
  /// be lost to a race between saving and submitting.
  Future<ObservationDetail> submit(
    String observationId, {
    String? strengths,
    String? areasForImprovement,
    String? actionItems,
    String? overallSummary,
  }) async {
    final data = await ApiClient.instance.post(
      '/observations/$observationId/submit',
      _writeUp(
        strengths: strengths,
        areasForImprovement: areasForImprovement,
        actionItems: actionItems,
        overallSummary: overallSummary,
      ),
    );
    return _read(data);
  }

  /// Drops the fields the caller left null. The backend treats an absent key
  /// as "leave this column alone", so omitting is meaningfully different from
  /// sending null.
  Map<String, dynamic> _writeUp({
    required String? strengths,
    required String? areasForImprovement,
    required String? actionItems,
    required String? overallSummary,
  }) =>
      {
        'strengths': ?strengths,
        'areasForImprovement': ?areasForImprovement,
        'actionItems': ?actionItems,
        'overallSummary': ?overallSummary,
      };

  ObservationDetail _read(Map<String, dynamic> data) =>
      ObservationDetail.fromJson(
        data['observation'] as Map<String, dynamic>? ??
            const <String, dynamic>{},
      );
}
