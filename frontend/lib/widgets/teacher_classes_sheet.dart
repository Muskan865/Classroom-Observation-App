import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../models/managed_user.dart';
import '../services/api_client.dart';
import '../services/user_management_service.dart';
import '../theme.dart';
import 'class_picker.dart';

const _ink = Color(0xFF1A1D26);

/// Opens the class assignment form for one teacher. Resolves to `true` when
/// the assignments changed, so the caller can refresh.
Future<bool?> showTeacherClassesSheet(
  BuildContext context, {
  required ManagedUser teacher,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _TeacherClassesSheet(teacher: teacher),
  );
}

class _TeacherClassesSheet extends StatefulWidget {
  const _TeacherClassesSheet({required this.teacher});

  final ManagedUser teacher;

  @override
  State<_TeacherClassesSheet> createState() => _TeacherClassesSheetState();
}

class _TeacherClassesSheetState extends State<_TeacherClassesSheet> {
  List<TeacherClass> _classes = const [];

  /// What the checkboxes drive, and what it started as — the Save button is
  /// only live once the two differ.
  Set<String> _selected = {};
  Set<String> _initial = {};

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final classes =
          await UserManagementService.instance.classesFor(widget.teacher.id);
      if (!mounted) return;
      setState(() {
        _classes = classes;
        _selected = {
          for (final option in classes)
            if (option.assigned) option.id,
        };
        _initial = {..._selected};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  bool get _changed => !setEquals(_selected, _initial);

  Future<void> _save() async {
    if (!_changed) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await UserManagementService.instance
          .setClasses(widget.teacher.id, _selected.toList());
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _saving = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not save the classes. Please try again.';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Classes',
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
            const SizedBox(height: 2),
            Text(
              '${widget.teacher.name} · '
              '${widget.teacher.branchName ?? 'No campus'}',
              style: const TextStyle(fontSize: 13, color: kLabelGrey),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_classes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Text(
                  _error ??
                      'This campus has no classes yet, so there is nothing to '
                          'assign.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: kLabelGrey),
                ),
              )
            else
              Flexible(child: _list()),
            if (_error != null && _classes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
              ),
            ],
            if (_classes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _selected.isEmpty
                          ? 'No classes selected'
                          : '${_selected.length} '
                              '${_selected.length == 1 ? 'class' : 'classes'} '
                              'selected',
                      style: const TextStyle(fontSize: 13, color: kLabelGrey),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: kNavy,
                      minimumSize: const Size(120, 46),
                    ),
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(_changed ? 'Save' : 'Done'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _list() {
    return SingleChildScrollView(
      padding: EdgeInsets.zero,
      child: ClassPicker(
        classes: _classes,
        selected: _selected,
        enabled: !_saving,
        onToggle: (id, checked) => setState(() {
          if (checked) {
            _selected.add(id);
          } else {
            _selected.remove(id);
          }
        }),
      ),
    );
  }
}
