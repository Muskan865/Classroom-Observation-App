import 'package:flutter/material.dart';

import '../models/observation_detail.dart';
import '../models/observation_summary.dart';
import '../services/observation_service.dart';
import '../theme.dart';
import '../widgets/observer_status_label.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);
const _danger = Color(0xFFC0392B);

/// The write-up screen, for all three ways an observer reaches it.
///
/// Nothing is created by opening it. A task with no write-up yet starts a
/// blank form and stays entirely local until the observer saves or submits —
/// so browsing in and backing out leaves no draft behind. A task that already
/// has one is read back and pre-filled, and a submitted or acknowledged one
/// loads read-only, because the backend rejects edits past that point.
class ObservationFormScreen extends StatefulWidget {
  const ObservationFormScreen({
    super.key,
    required this.taskId,
    required this.classAssignmentId,
    required this.observationId,
    required this.teacherName,
    required this.classLabel,
    required this.dueDate,
    required this.assignedByName,
    required this.status,
  });

  /// `observation_tasks.id` when answering an assignment, null when the
  /// observer is starting one of their own.
  final String? taskId;

  /// `class_assignments.id` — what a self-initiated write-up attaches to
  /// instead of a task.
  final String classAssignmentId;

  /// `observations.id`, or null when nothing has been written yet.
  final String? observationId;

  // Taken as plain values rather than an ObserverTask so a history entry can
  // open this screen too — it knows the class but is not a dashboard task.
  // They also let the header render before (or without) any network call.
  final String teacherName;
  final String classLabel;

  /// Null for a self-initiated observation, which has no deadline.
  final String? dueDate;

  /// Known up front when the caller had it; otherwise filled in from the
  /// server copy once the write-up exists.
  final String? assignedByName;
  final ObservationStatus status;

  @override
  State<ObservationFormScreen> createState() => _ObservationFormScreenState();
}

class _ObservationFormScreenState extends State<ObservationFormScreen> {
  late Future<ObservationDetail?> _future = _load();

  final _strengths = TextEditingController();
  final _areas = TextEditingController();
  final _actions = TextEditingController();
  final _summary = TextEditingController();

  /// The row's id, or null while it does not exist yet.
  ///
  /// This is the whole of the "has it been created" state. It starts as
  /// whatever the task knew — null for a not-started task — and is filled in
  /// by the first successful save. Every write reads it to decide between
  /// creating and updating, so there is one fact to check rather than a
  /// separate bool that could drift out of step with it.
  late String? _observationId = widget.observationId;

  /// The server's copy, once there is one. Null means nothing has been
  /// created, so the header falls back to the task.
  ObservationDetail? _detail;

  bool _busy = false;

  /// Set by a real write, never by opening the screen — so backing out of an
  /// untouched form does not make the dashboard reload for nothing.
  bool _changed = false;

  /// What the four fields held the last time they agreed with the backend:
  /// empty strings before anything is created, otherwise whatever came back
  /// from the last load or save. Comparing against this is what makes an edit
  /// detectable without listening to every keystroke.
  String _savedStrengths = '';
  String _savedAreas = '';
  String _savedActions = '';
  String _savedSummary = '';

  /// True when the boxes hold something the backend has not been told about.
  ///
  /// A locked write-up can never be dirty — its fields are disabled — but the
  /// check is explicit so the answer does not depend on that staying true.
  bool get _isDirty {
    if (_status.isLockedForObserver) return false;

    return _strengths.text.trim() != _savedStrengths ||
        _areas.text.trim() != _savedAreas ||
        _actions.text.trim() != _savedActions ||
        _summary.text.trim() != _savedSummary;
  }

  @override
  void dispose() {
    _strengths.dispose();
    _areas.dispose();
    _actions.dispose();
    _summary.dispose();
    super.dispose();
  }

  /// Reads the existing write-up, or resolves to null when there is none to
  /// read — the not-started case makes no request at all.
  Future<ObservationDetail?> _load() async {
    final id = _observationId;
    if (id == null) return null;

    final detail = await ObservationService.instance.detail(id);
    _apply(detail);
    return detail;
  }

  void _apply(ObservationDetail detail) {
    _detail = detail;
    _observationId = detail.id;
    _strengths.text = detail.strengths ?? '';
    _areas.text = detail.areasForImprovement ?? '';
    _actions.text = detail.actionItems ?? '';
    _summary.text = detail.overallSummary ?? '';

    // The boxes now match the backend, so this is the new baseline — which is
    // what clears the dirty flag after a save as well as after a load.
    _savedStrengths = _strengths.text;
    _savedAreas = _areas.text;
    _savedActions = _actions.text;
    _savedSummary = _summary.text;
  }

  Future<void> _retry() async {
    final future = _load();
    setState(() {
      _future = future;
    });
    await future.then<void>((_) {}, onError: (Object _) {});
  }

  /// Creates the write-up when there is none yet, otherwise saves over it.
  /// Either way the observer's content goes up in a single request.
  Future<ObservationDetail> _persist() {
    final id = _observationId;
    final strengths = _strengths.text.trim();
    final areas = _areas.text.trim();
    final actions = _actions.text.trim();
    final summary = _summary.text.trim();

    if (id == null) {
      final taskId = widget.taskId;
      return ObservationService.instance.start(
        // A task when one was assigned; otherwise the class it is against.
        taskId: taskId,
        classAssignmentId: taskId == null ? widget.classAssignmentId : null,
        strengths: strengths,
        areasForImprovement: areas,
        actionItems: actions,
        overallSummary: summary,
      );
    }

    return ObservationService.instance.saveDraft(
      id,
      strengths: strengths,
      areasForImprovement: areas,
      actionItems: actions,
      overallSummary: summary,
    );
  }

  /// Runs [action], keeping one write in flight at a time and surfacing any
  /// failure as a snack bar rather than losing what the observer typed.
  Future<bool> _run(
    Future<ObservationDetail> Function() action,
    String successMessage, {
    bool closeOnSuccess = false,
  }) async {
    if (_busy) return false;
    setState(() => _busy = true);

    try {
      final updated = await action();
      // `context` is only safe to touch if this State is still on screen.
      if (!mounted) return true;

      setState(() {
        _apply(updated);
        _changed = true;
        _busy = false;
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(successMessage)));

      if (closeOnSuccess) Navigator.of(context).pop(true);
      return true;
    } catch (error) {
      if (!mounted) return false;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
      return false;
    }
  }

  Future<void> _saveDraft() => _run(_persist, 'Draft saved');

  /// Discards the draft.
  ///
  /// Only offered once one exists — there is nothing to delete before the first
  /// save, and backing out already covers that. The assignment itself is left
  /// alone, so a draft raised against one returns the assignment to
  /// "Not started"; a self-initiated draft has no assignment behind it and goes
  /// entirely.
  Future<void> _delete() async {
    final id = _observationId;
    if (id == null || _busy) return;

    final assigned = widget.taskId != null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this draft?'),
        content: Text(
          assigned
              ? 'What you have written will be deleted and the assignment will '
                  'go back to Not started. You can’t undo this.'
              : 'What you have written will be deleted. Nothing was assigned '
                  'for this class, so the observation will be gone entirely. '
                  'You can’t undo this.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: _danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ObservationService.instance.delete(id);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            assigned
                ? 'Draft deleted — the assignment is open again'
                : 'Draft deleted',
          ),
        ),
      );
      // Reports a change so the screen behind reloads; a direct pop is right
      // here because the unsaved-changes guard has nothing left to protect.
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  /// True when nothing has been written in any of the four sections.
  ///
  /// A draft may be empty — that is what a draft is for — but a submitted
  /// observation goes to the teacher, so it has to say something. The backend
  /// refuses either way; this is so the observer is told before a round trip
  /// and before being asked to confirm.
  bool get _isEmpty =>
      _strengths.text.trim().isEmpty &&
      _areas.text.trim().isEmpty &&
      _actions.text.trim().isEmpty &&
      _summary.text.trim().isEmpty;

  Future<void> _submit() async {
    if (_isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Write at least one section before submitting.',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Submit this observation?'),
        content: Text(
          'It will be shared with ${widget.teacherName} for review, and '
          'can no longer be edited.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    // Submitting something that was never created has to create it first —
    // there is no id to submit against otherwise. The two steps are safe to
    // split: if the submit half fails, the work is saved as a draft rather
    // than lost, and the observer can just tap Submit again.
    if (_observationId == null) {
      final created = await _run(_persist, 'Draft saved');
      if (!created || !mounted) return;
    }

    final id = _observationId;
    if (id == null) return;

    await _run(
      () => ObservationService.instance.submit(
        id,
        strengths: _strengths.text.trim(),
        areasForImprovement: _areas.text.trim(),
        actionItems: _actions.text.trim(),
        overallSummary: _summary.text.trim(),
      ),
      'Observation submitted',
      closeOnSuccess: true,
    );
  }

  /// The single exit path. Everything that leaves this screen without saving
  /// goes through here, so the guard cannot be sidestepped by one of them.
  Future<void> _handleBack() async {
    if (_isDirty) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('You have unsaved changes'),
          content: const Text(
            'Anything you have typed since the last save will be lost.',
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFC0392B)),
              child: const Text('Leave'),
            ),
          ],
        ),
      );

      if (leave != true) return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(_changed);
  }

  ObservationStatus get _status => _detail?.status ?? widget.status;

  String get _title {
    if (_status.isLockedForObserver) return 'Observation';
    return _observationId == null ? 'New Observation' : 'Edit Observation';
  }

  @override
  Widget build(BuildContext context) {
    final locked = _status.isLockedForObserver;

    // Every way out lands here — the arrow, the gesture, the system back
    // button — so both the unsaved-changes guard and the "did anything
    // change" result are applied once, in one place. A successful submit pops
    // directly instead, which is intended: it has just saved, so there is
    // nothing to warn about.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          title: Text(
            _title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            // maybePop consults PopScope; a direct pop would skip the guard.
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          actions: [
            // Only once a draft exists, and only while it is still editable:
            // before the first save there is nothing to delete, and a
            // submitted one is not deleted from this screen.
            if (_observationId != null && !locked)
              IconButton(
                tooltip: 'Delete draft',
                icon: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline, color: _danger),
                onPressed: _busy ? null : _delete,
              ),
          ],
        ),
        body: FutureBuilder<ObservationDetail?>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return _ErrorState(
                message: '${snapshot.error}',
                onRetry: _retry,
              );
            }

            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ObservationContextCard(
                          teacherName: widget.teacherName,
                          classLabel: widget.classLabel,
                          dueDate: widget.dueDate,
                          status: _status,
                          observedLabel: _detail?.observationDateLabel,
                          // The server copy wins once it exists — it is the
                          // only source that knows a self-initiated write-up
                          // has no assigner at all.
                          assignedByName:
                              _detail?.assignedByName ?? widget.assignedByName,
                          selfInitiated:
                              _detail?.selfInitiated ?? widget.taskId == null,
                        ),
                        const SizedBox(height: 20),
                        _Field(
                          label: 'STRENGTHS',
                          hint: 'What did the teacher do well?',
                          controller: _strengths,
                          enabled: !locked,
                        ),
                        _Field(
                          label: 'AREAS FOR IMPROVEMENT',
                          hint: 'What could be developed?',
                          controller: _areas,
                          enabled: !locked,
                        ),
                        _Field(
                          label: 'ACTION ITEMS',
                          hint: 'Specific, measurable follow-up steps…',
                          controller: _actions,
                          enabled: !locked,
                        ),
                        _Field(
                          label: 'OVERALL SUMMARY',
                          hint: 'Overview of the whole observation',
                          controller: _summary,
                          enabled: !locked,
                        ),
                      ],
                    ),
                  ),
                ),
                _Footer(
                  locked: locked,
                  status: _status,
                  busy: _busy,
                  onSaveDraft: _saveDraft,
                  onSubmit: _submit,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The teacher/class header. Takes plain values so both the form and the
/// read-only view can render it from whatever they happen to hold.
class ObservationContextCard extends StatelessWidget {
  const ObservationContextCard({
    super.key,
    required this.teacherName,
    required this.classLabel,
    required this.dueDate,
    required this.status,
    required this.observedLabel,
    this.assignedByName,
    this.selfInitiated = false,
  });

  final String teacherName;
  final String classLabel;

  /// Null for a self-initiated observation, which has no deadline.
  final String? dueDate;
  final ObservationStatus status;

  /// Null until a write-up exists — only a saved row has an observation date.
  final String? observedLabel;

  /// The coordinator who raised the assignment, when one is known.
  final String? assignedByName;

  /// True when there is no assignment behind this observation at all.
  final bool selfInitiated;

  @override
  Widget build(BuildContext context) {
    final observed = observedLabel;
    final due = dueDate;
    final assigner = assignedByName;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  teacherName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: kNavy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: status.tint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.observerLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: status.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            classLabel,
            style: const TextStyle(fontSize: 12.5, color: _ink),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (observed != null) ...[
                const Icon(Icons.event_outlined, size: 13, color: kLabelGrey),
                const SizedBox(width: 4),
                Text(
                  'Observed $observed',
                  style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                ),
                const SizedBox(width: 12),
              ],
              // A self-initiated observation answers no assignment, so it has
              // no deadline to show — it says so rather than showing nothing.
              Icon(
                due == null ? Icons.bolt_outlined : Icons.flag_outlined,
                size: 13,
                color: kLabelGrey,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  due == null
                      ? 'Self-initiated'
                      : 'Due ${formatObservationDate(due)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                selfInitiated
                    ? Icons.bolt_outlined
                    : Icons.assignment_ind_outlined,
                size: 13,
                color: kLabelGrey,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  // An assignment made before `assigned_by` existed has no
                  // author to name, so it says only that it was assigned
                  // rather than inventing one.
                  selfInitiated
                      ? 'Started by you — no assignment behind it'
                      : assigner == null
                          ? 'From an assignment'
                          : 'Assigned by $assigner',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w800,
              color: kLabelGrey,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            enabled: enabled,
            maxLines: null,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 13.5, height: 1.4, color: _ink),
            decoration: InputDecoration(
              hintText: enabled ? hint : null,
              hintStyle: const TextStyle(fontSize: 13.5, color: kLabelGrey),
              // A locked write-up should read as a document, not a dead form.
              fillColor: enabled ? Colors.white : const Color(0xFFF7F8FB),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.locked,
    required this.status,
    required this.busy,
    required this.onSaveDraft,
    required this.onSubmit,
  });

  final bool locked;
  final ObservationStatus status;
  final bool busy;
  final VoidCallback onSaveDraft;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: locked
          ? Row(
              children: [
                Icon(Icons.lock_outline, size: 16, color: status.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    status.observerLockNote,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: kLabelGrey,
                    ),
                  ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  onPressed: busy ? null : onSubmit,
                  child: busy
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Submit Observation'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: busy ? null : onSaveDraft,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kNavy,
                    minimumSize: const Size.fromHeight(50),
                    side: const BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Save Draft'),
                ),
              ],
            ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
      children: [
        const Icon(Icons.cloud_off_outlined, size: 32, color: kLabelGrey),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: kLabelGrey),
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );
  }
}
