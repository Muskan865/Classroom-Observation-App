import 'observation_summary.dart';

/// Counts arrive as JSON numbers, but a stray string would otherwise throw on
/// a hard cast — the same guard the teacher dashboard uses.
int _asInt(Object? value) =>
    value is int ? value : int.tryParse('${value ?? ''}') ?? 0;

/// An observer is measured on the work assigned to them, so unlike the
/// teacher's figures a task with no write-up yet is still counted: [total] is
/// [pending] + [completed], where completed means submitted or acknowledged.
class ObserverStats {
  const ObserverStats({
    required this.total,
    required this.pending,
    required this.completed,
  });

  final int total;
  final int pending;
  final int completed;

  factory ObserverStats.fromJson(Map<String, dynamic> json) => ObserverStats(
        total: _asInt(json['total']),
        pending: _asInt(json['pending']),
        completed: _asInt(json['completed']),
      );
}

/// One assignment: observe this teacher's class by this date.
class ObserverTask {
  const ObserverTask({
    required this.id,
    required this.classAssignmentId,
    required this.observationId,
    required this.teacherName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.dueDate,
    required this.assignedByName,
    required this.observationDate,
    required this.selfInitiated,
    required this.date,
    required this.status,
  });

  /// `observation_tasks.id`, or null when the observer raised this themselves
  /// with no assignment behind it. Never null at the same time as
  /// [observationId] — a row is one or the other, or both.
  final String? id;

  /// `class_assignments.id` — the teacher's posting this task observes.
  ///
  /// Several tasks can share one posting (a class observed more than once),
  /// so the per-class history is keyed on this, not on [id].
  final String classAssignmentId;

  /// `observations.id`, or null while the task has no write-up yet — which is
  /// what separates "Start observation" from "Resume draft".
  final String? observationId;
  final String teacherName;
  final String subject;
  final String gradeLevel;
  final String academicYear;

  /// The assignment's deadline; null for a self-initiated observation.
  final String? dueDate;

  /// The coordinator who raised the assignment. Null when self-initiated, and
  /// also for assignments made before the column existed.
  final String? assignedByName;

  /// Null until the observation exists.
  final String? observationDate;

  /// True when the observer raised this without an assignment.
  final bool selfInitiated;

  /// The date to show: when it happened, else when it is due.
  final String date;
  final ObservationStatus status;

  /// True once a write-up row exists, whatever state it is in.
  bool get hasStarted => observationId != null;

  String get dateLabel => formatObservationDate(date);

  String get dateCaption => observationDate == null ? 'Due' : 'Observed';

  /// "Grade 2 · English Literacy", or just the grade when there is no subject.
  String get classLabel =>
      subject.isEmpty ? gradeLevel : '$gradeLevel · $subject';

  factory ObserverTask.fromJson(Map<String, dynamic> json) => ObserverTask(
        id: json['id'] as String?,
        classAssignmentId: json['classAssignmentId'] as String? ?? '',
        observationId: json['observationId'] as String?,
        teacherName: json['teacherName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        dueDate: json['dueDate'] as String?,
        assignedByName: json['assignedByName'] as String?,
        observationDate: json['observationDate'] as String?,
        selfInitiated: json['selfInitiated'] as bool? ?? false,
        date: json['date'] as String? ?? '',
        status: ObservationStatus.fromApiValue(json['status']),
      );
}

/// One section on the dashboard — every task this observer holds in a grade.
class ObserverGradeGroup {
  const ObserverGradeGroup({
    required this.gradeLevel,
    required this.total,
    required this.pending,
    required this.completed,
    required this.tasks,
  });

  final String gradeLevel;
  final int total;
  final int pending;
  final int completed;
  final List<ObserverTask> tasks;

  // Deliberately no subject count here: this group only covers classes with
  // work, so counting it would under-report the grade. The "N subjects"
  // captions read ObserverGradeView, which is built from the campus roster.

  factory ObserverGradeGroup.fromJson(Map<String, dynamic> json) =>
      ObserverGradeGroup(
        gradeLevel: json['gradeLevel'] as String? ?? '',
        total: _asInt(json['total']),
        pending: _asInt(json['pending']),
        completed: _asInt(json['completed']),
        tasks: (json['tasks'] as List<dynamic>? ?? const [])
            .map((e) => ObserverTask.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}

/// One class on the observer's campus, whether or not anything has been
/// assigned or written for it.
class ObserverCampusClass {
  const ObserverCampusClass({
    required this.classAssignmentId,
    required this.teacherName,
    required this.subject,
    required this.gradeLevel,
    required this.academicYear,
    required this.totalObservations,
    required this.openTaskId,
    required this.openTaskDueDate,
  });

  /// `class_assignments.id`.
  final String classAssignmentId;
  final String teacherName;
  final String subject;
  final String gradeLevel;
  final String academicYear;

  /// Observations for this class by anyone on the campus, excluding
  /// colleagues' unsubmitted drafts.
  final int totalObservations;

  /// An assignment on this class with nothing written yet, when there is one.
  final String? openTaskId;
  final String? openTaskDueDate;

  factory ObserverCampusClass.fromJson(Map<String, dynamic> json) =>
      ObserverCampusClass(
        classAssignmentId: json['classAssignmentId'] as String? ?? '',
        teacherName: json['teacherName'] as String? ?? '',
        subject: json['subject'] as String? ?? '',
        gradeLevel: json['gradeLevel'] as String? ?? '',
        academicYear: json['academicYear'] as String? ?? '',
        totalObservations: _asInt(json['totalObservations']),
        openTaskId: json['openTaskId'] as String?,
        openTaskDueDate: json['openTaskDueDate'] as String?,
      );
}

/// A subject card on the home screen: one class, annotated with how much of it
/// has actually been observed. Zero is a normal answer.
class ObserverSubjectView {
  const ObserverSubjectView({
    required this.campusClass,
    required this.observations,
    required this.pending,
    required this.lastObservationDate,
  });

  final ObserverCampusClass campusClass;

  /// Write-ups *this* observer has made for the class — not tasks, so an
  /// assignment nobody has started still reads as zero.
  final int observations;

  /// This observer's outstanding work on the class: assignments nobody has
  /// started, plus their own unfinished drafts.
  final int pending;
  final String? lastObservationDate;

  /// Observations by anyone on the campus, colleagues' drafts excluded.
  int get totalObservations => campusClass.totalObservations;

  String get classAssignmentId => campusClass.classAssignmentId;
  String get subject => campusClass.subject;
  String get gradeLevel => campusClass.gradeLevel;
  String get teacherName => campusClass.teacherName;

  String get totalLabel => '$totalObservations total';

  String get mineLabel => '$observations mine';

  String get pendingLabel => '$pending pending';

  String get lastObservationLabel {
    final date = lastObservationDate;
    return date == null ? 'No observations' : formatObservationDate(date);
  }
}

/// One entry in the grade selector, with the subjects it holds.
class ObserverGradeView {
  const ObserverGradeView({required this.gradeLevel, required this.subjects});

  final String gradeLevel;
  final List<ObserverSubjectView> subjects;

  int get observedCount =>
      subjects.where((subject) => subject.observations > 0).length;
}

class ObserverDashboardData {
  const ObserverDashboardData({
    required this.campusName,
    required this.gradeRange,
    required this.stats,
    required this.actionRequired,
    required this.gradeGroups,
    required this.campusClasses,
  });

  final String? campusName;
  final String? gradeRange;
  final ObserverStats stats;

  /// Tasks the observer still has to write up — not_started or draft.
  final List<ObserverTask> actionRequired;

  /// Work only: grades where something has been assigned or written. The stats
  /// and [actionRequired] are built from this, so it must stay work-only.
  final List<ObserverGradeGroup> gradeGroups;

  /// The whole campus roster, already ordered by grade then subject.
  final List<ObserverCampusClass> campusClasses;

  /// The roster entry a work row belongs to.
  ///
  /// Starting an observation always goes through a class's history, so a row
  /// that names only a task has to be resolved back to its class. The roster
  /// entry is preferred because it alone knows which assignment is still open;
  /// a class since unposted falls back to what the row itself carries, so the
  /// tap still lands somewhere rather than doing nothing.
  ObserverCampusClass campusClassFor(ObserverTask task) {
    for (final campusClass in campusClasses) {
      if (campusClass.classAssignmentId == task.classAssignmentId) {
        return campusClass;
      }
    }

    return ObserverCampusClass(
      classAssignmentId: task.classAssignmentId,
      teacherName: task.teacherName,
      subject: task.subject,
      gradeLevel: task.gradeLevel,
      academicYear: task.academicYear,
      // This fallback only ever feeds navigation, never a card, so the count
      // has nothing to report.
      totalObservations: 0,
      // Only a task with nothing written is an assignment still to be answered.
      openTaskId: task.observationId == null ? task.id : null,
      openTaskDueDate: task.observationId == null ? task.dueDate : null,
    );
  }

  /// The grade selector and its subject cards.
  ///
  /// Built from the roster, not from [gradeGroups] — every grade on the campus
  /// appears, and every subject under it, however little has been observed.
  /// The observation counts are joined on from the work rows by class.
  List<ObserverGradeView> get gradeViews {
    final counts = <String, int>{};
    final pending = <String, int>{};
    final latest = <String, String>{};

    // Both figures come from gradeGroups, which is the caller's own work — the
    // campus-wide total arrives separately on each roster entry.
    for (final group in gradeGroups) {
      for (final task in group.tasks) {
        final id = task.classAssignmentId;

        // Not started, or started and not yet submitted: still theirs to do.
        if (task.observationId == null ||
            task.status == ObservationStatus.draft) {
          pending[id] = (pending[id] ?? 0) + 1;
        }

        // A task with nothing written is not an observation.
        if (task.observationId == null) continue;

        counts[id] = (counts[id] ?? 0) + 1;

        final date = task.observationDate;
        final best = latest[id];
        if (date != null && (best == null || date.compareTo(best) > 0)) {
          latest[id] = date;
        }
      }
    }

    // campusClasses arrives grade-then-subject ordered and Dart maps keep
    // insertion order, so the grades come out ordered for free.
    final byGrade = <String, List<ObserverSubjectView>>{};
    for (final campusClass in campusClasses) {
      (byGrade[campusClass.gradeLevel] ??= <ObserverSubjectView>[]).add(
        ObserverSubjectView(
          campusClass: campusClass,
          observations: counts[campusClass.classAssignmentId] ?? 0,
          pending: pending[campusClass.classAssignmentId] ?? 0,
          lastObservationDate: latest[campusClass.classAssignmentId],
        ),
      );
    }

    return [
      for (final entry in byGrade.entries)
        ObserverGradeView(gradeLevel: entry.key, subjects: entry.value),
    ];
  }

  /// The campus line under the greeting. Campus names normally state their own
  /// range — "Early Years Campus (PG – Gr 3)" — so a parenthetical is taken as
  /// the name having said it already; the derived range only fills in for
  /// names that carry none.
  String get campusLabel {
    final campus = campusName;
    if (campus == null) return 'Classroom Observation';

    final range = gradeRange;
    if (range == null || campus.contains('(')) return campus;
    return '$campus ($range)';
  }

  factory ObserverDashboardData.fromJson(Map<String, dynamic> json) =>
      ObserverDashboardData(
        campusName: json['campusName'] as String?,
        gradeRange: json['gradeRange'] as String?,
        stats: ObserverStats.fromJson(
          json['stats'] as Map<String, dynamic>? ?? const <String, dynamic>{},
        ),
        actionRequired: (json['actionRequired'] as List<dynamic>? ?? const [])
            .map((e) => ObserverTask.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        gradeGroups: (json['gradeGroups'] as List<dynamic>? ?? const [])
            .map((e) => ObserverGradeGroup.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
        campusClasses: (json['campusClasses'] as List<dynamic>? ?? const [])
            .map((e) => ObserverCampusClass.fromJson(e as Map<String, dynamic>))
            .toList(growable: false),
      );
}
