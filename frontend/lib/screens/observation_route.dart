import 'package:flutter/material.dart';

import '../models/observable_class.dart';
import '../models/observation_summary.dart';
import '../models/observer_class_history.dart';
import '../models/observer_dashboard.dart';
import '../widgets/observer_status_label.dart';
import 'observation_form_screen.dart';
import 'observer_observation_detail_screen.dart';

/// Opens an observation in whichever view its state calls for.
///
/// The editable form and the read-only view are separate screens — they share
/// almost nothing beyond a header — so the rule that chooses between them is
/// kept here rather than repeated at each of the three places that navigate.
/// Change it once and Home, the Observations tab and the history list all
/// follow.
///
/// Returns true when something was written, so the caller knows to reload.
Future<bool?> _open(
  BuildContext context, {
  required String? taskId,
  required String classAssignmentId,
  required String? observationId,
  required ObservationStatus status,
  required String teacherName,
  required String classLabel,
  required String? dueDate,
  required String? assignedByName,
  /// False when a colleague wrote it. The backend already withholds their
  /// drafts, so a colleague's row is always read-only anyway — this makes the
  /// client refuse to open the editor for one regardless.
  bool isOwn = true,
}) {
  // Submitted and acknowledged work is read-only: the backend rejects edits
  // past that point, so offering them would only produce a 409.
  if ((status.isLockedForObserver || !isOwn) && observationId != null) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            ObserverObservationDetailScreen(observationId: observationId),
      ),
    );
  }

  return Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => ObservationFormScreen(
        taskId: taskId,
        classAssignmentId: classAssignmentId,
        observationId: observationId,
        teacherName: teacherName,
        classLabel: classLabel,
        dueDate: dueDate,
        assignedByName: assignedByName,
        status: status,
      ),
    ),
  );
}

/// From the dashboard — a subject card or a row in the Observations tab.
Future<bool?> openObserverTask(BuildContext context, ObserverTask task) => _open(
      context,
      taskId: task.id,
      classAssignmentId: task.classAssignmentId,
      observationId: task.observationId,
      status: task.status,
      teacherName: task.teacherName,
      classLabel: task.classLabel,
      dueDate: task.dueDate,
      assignedByName: task.assignedByName,
    );

/// From a class's history view — the only place an observation is started.
///
/// Takes a class rather than a task so it covers both cases: it answers the
/// open assignment when there is one, and raises a self-initiated observation
/// when there is not.
Future<bool?> openObservableClass(
  BuildContext context,
  ObservableClass entry,
) =>
    _open(
      context,
      // Starting from the open task when there is one keeps the assignment and
      // the write-up joined, instead of leaving the task looking untouched
      // beside a separate self-initiated observation.
      taskId: entry.openTaskId,
      classAssignmentId: entry.id,
      observationId: null,
      status: ObservationStatus.notStarted,
      teacherName: entry.teacherName,
      classLabel: entry.classLabel,
      dueDate: entry.dueDate,
      // The picker knows the class, not who assigned it; the form fills this
      // in once the write-up exists and can be read back.
      assignedByName: null,
    );

/// From the history list, where the class context comes from the header
/// rather than from a dashboard task.
Future<bool?> openHistoryEntry(
  BuildContext context, {
  required ObserverClassHistory history,
  required ObserverClassObservation entry,
}) =>
    _open(
      context,
      taskId: entry.taskId,
      classAssignmentId: history.classAssignmentId,
      observationId: entry.id,
      status: entry.status,
      teacherName: history.teacherName,
      classLabel: history.classLabel,
      dueDate: entry.dueDate,
      assignedByName: entry.assignedByName,
      isOwn: entry.isOwn,
    );
