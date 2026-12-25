import 'package:flutter/material.dart';

import '../models/assignment_options.dart';
import '../models/coordinator_dashboard.dart';
import '../services/api_client.dart';
import '../services/observation_task_service.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _friendlyDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Opens the "new assignment" form. Resolves to `true` when a task was
/// created, so the caller can refresh.
Future<bool?> showNewAssignmentSheet(
  BuildContext context, {
  String? initialCampusId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _NewAssignmentSheet(initialCampusId: initialCampusId),
  );
}

class _NewAssignmentSheet extends StatefulWidget {
  const _NewAssignmentSheet({this.initialCampusId});

  final String? initialCampusId;

  @override
  State<_NewAssignmentSheet> createState() => _NewAssignmentSheetState();
}

class _NewAssignmentSheetState extends State<_NewAssignmentSheet> {
  late final Future<AssignmentOptions> _options = ObservationTaskService.instance
      .fetchOptions()
      .then(_selectInitialCampus);

  CampusAssignmentOptions? _campus;
  AssignmentOptionClass? _classAssignment;
  AssignmentOptionObserver? _observer;
  DateTime? _dueDate;

  bool _submitting = false;
  String? _error;

  AssignmentOptions _selectInitialCampus(AssignmentOptions options) {
    for (final campus in options.campuses) {
      if (campus.id == widget.initialCampusId) {
        _campus = campus;
        return options;
      }
    }
    _campus = options.campuses.isEmpty ? null : options.campuses.first;
    return options;
  }

  void _onCampusChanged(CampusAssignmentOptions? campus) {
    setState(() {
      _campus = campus;
      _classAssignment = null;
      _observer = null;
      _error = null;
    });
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    // Today is the earliest an observation can be booked for — the backend
    // rejects a past date too, so the picker only saves the round trip.
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? today,
      firstDate: today,
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _submit() async {
    final classAssignment = _classAssignment;
    final observer = _observer;
    final dueDate = _dueDate;

    if (classAssignment == null || observer == null || dueDate == null) {
      setState(() => _error = 'Pick a class, an observer and a due date.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ObservationTaskService.instance.create(
        classAssignmentId: classAssignment.id,
        observerId: observer.id,
        dueDate: _isoDate(dueDate),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not create the assignment. Please try again.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: FutureBuilder<AssignmentOptions>(
        future: _options,
        builder: (context, snapshot) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'New Assignment',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: kLabelGrey),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Assign an observer to a teacher’s class.',
                style: TextStyle(fontSize: 13, color: kLabelGrey),
              ),
              const SizedBox(height: 20),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                _Message('${snapshot.error}')
              else
                ..._form(snapshot.data!),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _form(AssignmentOptions options) {
    final campus = _campus;

    if (options.campuses.isEmpty) {
      return const [_Message('No campuses have been set up yet.')];
    }

    return [
      if (options.campuses.length > 1) ...[
        const _FieldLabel('Campus'),
        DropdownButtonFormField<CampusAssignmentOptions>(
          initialValue: campus,
          isExpanded: true,
          items: [
            for (final option in options.campuses)
              DropdownMenuItem(
                value: option,
                child: Text(option.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _submitting ? null : _onCampusChanged,
        ),
        const SizedBox(height: 16),
      ],
      if (campus != null && !campus.isAssignable)
        _Message(
          campus.observers.isEmpty
              ? '${campus.name} has no observers yet. Add one before assigning.'
              : '${campus.name} has no active classes yet.',
        )
      else if (campus != null) ...[
        const _FieldLabel('Class & teacher'),
        DropdownButtonFormField<AssignmentOptionClass>(
          // Keyed on the campus so switching campus clears the selection.
          key: ValueKey('class-${campus.id}'),
          initialValue: _classAssignment,
          isExpanded: true,
          hint: const Text('Select a class'),
          items: [
            for (final option in campus.classAssignments)
              DropdownMenuItem(
                value: option,
                child: Text(option.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _submitting
              ? null
              : (value) => setState(() => _classAssignment = value),
        ),
        const SizedBox(height: 16),
        const _FieldLabel('Observer'),
        DropdownButtonFormField<AssignmentOptionObserver>(
          key: ValueKey('observer-${campus.id}'),
          initialValue: _observer,
          isExpanded: true,
          hint: const Text('Select an observer'),
          items: [
            for (final option in campus.observers)
              DropdownMenuItem(
                value: option,
                child: Text(option.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged:
              _submitting ? null : (value) => setState(() => _observer = value),
        ),
        const SizedBox(height: 16),
        const _FieldLabel('Due date'),
        InkWell(
          onTap: _submitting ? null : _pickDueDate,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.event_outlined),
            ),
            child: Text(
              _dueDate == null ? 'Select a date' : _friendlyDate(_dueDate!),
              style: TextStyle(
                fontSize: 15,
                color: _dueDate == null ? kLabelGrey : _ink,
              ),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Create assignment'),
        ),
      ],
    ];
  }
}

/// Opens the "reassign" form for an assignment nobody has submitted yet.
/// Resolves to `true` when something was changed, so the caller can refresh.
Future<bool?> showReassignSheet(
  BuildContext context, {
  required String campusId,
  required String taskId,
  required ObserverAssignment assignment,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _ReassignSheet(
      campusId: campusId,
      taskId: taskId,
      assignment: assignment,
    ),
  );
}

class _ReassignSheet extends StatefulWidget {
  const _ReassignSheet({
    required this.campusId,
    required this.taskId,
    required this.assignment,
  });

  final String campusId;
  final String taskId;
  final ObserverAssignment assignment;

  @override
  State<_ReassignSheet> createState() => _ReassignSheetState();
}

class _ReassignSheetState extends State<_ReassignSheet> {
  late final Future<List<AssignmentOptionObserver>> _observers =
      ObservationTaskService.instance.fetchOptions().then(_forCampus);

  AssignmentOptionObserver? _observer;
  late DateTime? _dueDate = DateTime.tryParse(widget.assignment.dueDate ?? '');

  bool _submitting = false;
  String? _error;

  /// The campus's observers, with whoever holds the assignment preselected —
  /// so the form opens on the current state and "changed" means changed.
  List<AssignmentOptionObserver> _forCampus(AssignmentOptions options) {
    for (final campus in options.campuses) {
      if (campus.id != widget.campusId) continue;
      for (final observer in campus.observers) {
        if (observer.id == widget.assignment.observerId) _observer = observer;
      }
      return campus.observers;
    }
    return const [];
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _dueDate;
    final picked = await showDatePicker(
      context: context,
      // An overdue assignment opens on today: the picker refuses an initial
      // date earlier than `firstDate`.
      initialDate: current != null && current.isAfter(today) ? current : today,
      firstDate: today,
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _submit() async {
    final observer = _observer;
    final dueDate = _dueDate;

    // Only what actually moved is sent, so leaving the date alone cannot trip
    // the backend's "not in the past" rule on an already-overdue assignment.
    final nextObserverId =
        observer == null || observer.id == widget.assignment.observerId
            ? null
            : observer.id;
    final nextDueDate =
        dueDate == null || _isoDate(dueDate) == widget.assignment.dueDate
            ? null
            : _isoDate(dueDate);

    if (nextObserverId == null && nextDueDate == null) {
      setState(() => _error = 'Pick a different observer or a new due date.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ObservationTaskService.instance.reassign(
        widget.taskId,
        observerId: nextObserverId,
        dueDate: nextDueDate,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not reassign this observation. Please try again.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: FutureBuilder<List<AssignmentOptionObserver>>(
        future: _observers,
        builder: (context, snapshot) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Reassign Observation',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: kLabelGrey),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.assignment.classLabel} — '
                '${widget.assignment.teacherName}',
                style: const TextStyle(fontSize: 13, color: kLabelGrey),
              ),
              // The tile reports a draft as not started, so this is the only
              // warning before another observer takes the work over.
              if (widget.assignment.hasDraft) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDF3D9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${widget.assignment.observerName} has started writing this '
                    'up. Handing it to another observer discards their '
                    'unfinished notes; moving only the date keeps them.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9A7412),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                _Message('${snapshot.error}')
              else
                ..._form(snapshot.data ?? const []),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _form(List<AssignmentOptionObserver> observers) {
    if (observers.isEmpty) {
      return const [_Message('This campus has no observers to reassign to.')];
    }

    return [
      const _FieldLabel('Observer'),
      DropdownButtonFormField<AssignmentOptionObserver>(
        initialValue: _observer,
        isExpanded: true,
        hint: const Text('Select an observer'),
        items: [
          for (final option in observers)
            DropdownMenuItem(
              value: option,
              child: Text(option.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged:
            _submitting ? null : (value) => setState(() => _observer = value),
      ),
      const SizedBox(height: 16),
      const _FieldLabel('Due date'),
      InkWell(
        onTap: _submitting ? null : _pickDueDate,
        borderRadius: BorderRadius.circular(10),
        child: InputDecorator(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.event_outlined),
          ),
          child: Text(
            _dueDate == null ? 'Select a date' : _friendlyDate(_dueDate!),
            style: TextStyle(
              fontSize: 15,
              color: _dueDate == null ? kLabelGrey : _ink,
            ),
          ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 14),
        Text(
          _error!,
          style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
        ),
      ],
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _submitting ? null : _submit,
        child: _submitting
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text('Save changes'),
      ),
    ];
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: kLabelGrey,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: kLabelGrey),
      ),
    );
  }
}
