import 'package:flutter/material.dart';

import '../models/managed_user.dart';
import '../models/user_role.dart';
import '../services/api_client.dart';
import '../services/user_management_service.dart';
import '../theme.dart';
import 'class_picker.dart';

const _ink = Color(0xFF1A1D26);

/// Opens the add/edit user form. Pass [user] to edit, omit it to add.
/// Resolves to `true` when something was saved.
Future<bool?> showUserFormSheet(
  BuildContext context, {
  ManagedUser? user,
  UserRole? initialRole,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _UserFormSheet(user: user, initialRole: initialRole),
  );
}

class _UserFormSheet extends StatefulWidget {
  const _UserFormSheet({this.user, this.initialRole});

  final ManagedUser? user;
  final UserRole? initialRole;

  @override
  State<_UserFormSheet> createState() => _UserFormSheetState();
}

class _UserFormSheetState extends State<_UserFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user?.name ?? '');
  late final _email = TextEditingController(text: widget.user?.email ?? '');
  late final _phone = TextEditingController(text: widget.user?.phone ?? '');
  final _password = TextEditingController();

  late final Future<List<Branch>> _branches =
      UserManagementService.instance.branches();

  late UserRole _role =
      widget.user?.uiRole ?? widget.initialRole ?? UserRole.teacher;
  late String? _branchId = widget.user?.branchId;

  /// The selected campus's classes, and which of them this teacher holds.
  /// Only ever populated for a teacher with a campus chosen.
  List<TeacherClass> _classes = const [];
  final Set<String> _selectedClasses = {};

  /// The campus `_classes` was loaded for, so switching back and forth does not
  /// refetch, and switching away cannot leave a stale list ticked.
  String? _classesFor;
  bool _loadingClasses = false;
  String? _classesError;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.user != null;
  bool get _needsBranch => _role != UserRole.coordinator;
  bool get _needsClasses => _role == UserRole.teacher;

  @override
  void initState() {
    super.initState();
    if (_needsClasses && _branchId != null) _loadClasses();
  }

  /// Loads the campus's classes. Editing a teacher whose campus has not changed
  /// starts from what they already hold; anything else starts from nothing,
  /// because classes belong to one campus and do not survive a move.
  Future<void> _loadClasses() async {
    final branchId = _branchId;

    if (!_needsClasses || branchId == null) {
      setState(() {
        _classes = const [];
        _selectedClasses.clear();
        _classesFor = null;
        _classesError = null;
      });
      return;
    }

    if (_classesFor == branchId) return;

    setState(() {
      _loadingClasses = true;
      _classesError = null;
    });

    final service = UserManagementService.instance;
    final unchanged = _isEdit && branchId == widget.user!.branchId;

    try {
      final classes = unchanged
          ? await service.classesFor(widget.user!.id)
          : await service.campusClasses(branchId);
      if (!mounted) return;
      setState(() {
        _classes = classes;
        _classesFor = branchId;
        _selectedClasses
          ..clear()
          ..addAll(
            classes.where((option) => option.assigned).map((o) => o.id),
          );
        _loadingClasses = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _classesError = '$e';
        _loadingClasses = false;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_needsBranch && _branchId == null) {
      setState(() => _error = 'Pick a campus for this user.');
      return;
    }

    // A teacher nobody can observe is not a useful account, so the classes are
    // part of the form rather than a step someone might skip.
    if (_needsClasses && _selectedClasses.isEmpty) {
      setState(() => _error = 'Pick at least one class for this teacher.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final service = UserManagementService.instance;
      final branchId = _needsBranch ? _branchId : null;
      final classIds = _needsClasses ? _selectedClasses.toList() : null;

      if (_isEdit) {
        await service.update(
          widget.user!.id,
          name: _name.text.trim(),
          email: _email.text.trim(),
          phone: _phone.text.trim(),
          password: _password.text,
          role: _role.apiValue,
          branchId: branchId,
          classIds: classIds,
        );
      } else {
        await service.create(
          name: _name.text.trim(),
          email: _email.text.trim(),
          password: _password.text,
          role: _role.apiValue,
          phone: _phone.text.trim(),
          branchId: branchId,
          classIds: classIds,
        );
      }

      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _saving = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not save the user. Please try again.';
        _saving = false;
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
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit ? 'Edit User' : 'Add User',
                      style: const TextStyle(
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
              const SizedBox(height: 16),
              const _FieldLabel('Full name'),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'e.g. Nour Al-Amin'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Email'),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(hintText: 'name@bridgeschool.edu'),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return 'Email is required';
                  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Phone (optional)'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: '+971 50 000 0000'),
              ),
              const SizedBox(height: 16),
              _FieldLabel(_isEdit ? 'New password (leave blank to keep)' : 'Password'),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'At least 8 characters'),
                validator: (v) {
                  final value = v ?? '';
                  if (_isEdit && value.isEmpty) return null;
                  if (value.length < 8) return 'Use at least 8 characters';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Role'),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                isExpanded: true,
                items: [
                  for (final role in UserRole.values)
                    DropdownMenuItem(value: role, child: Text(role.label)),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        setState(() {
                          _role = value ?? _role;
                          _error = null;
                        });
                        _loadClasses();
                      },
              ),
              if (_needsBranch) ...[
                const SizedBox(height: 16),
                const _FieldLabel('Campus'),
                FutureBuilder<List<Branch>>(
                  future: _branches,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator(minHeight: 2);
                    }
                    if (snapshot.hasError) {
                      return Text(
                        '${snapshot.error}',
                        style: const TextStyle(fontSize: 13, color: kLabelGrey),
                      );
                    }

                    final branches = snapshot.data ?? const <Branch>[];
                    final selected =
                        branches.any((b) => b.id == _branchId) ? _branchId : null;

                    return DropdownButtonFormField<String>(
                      initialValue: selected,
                      isExpanded: true,
                      hint: const Text('Select a campus'),
                      items: [
                        for (final branch in branches)
                          DropdownMenuItem(
                            value: branch.id,
                            child: Text(
                              branch.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              setState(() {
                                _branchId = value;
                                _error = null;
                              });
                              _loadClasses();
                            },
                    );
                  },
                ),
              ],
              if (_needsClasses) ..._classSection(),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_isEdit ? 'Save changes' : 'Add user'),
              ),
            ],
          ),
        ),
      ),
    );
  }
  /// Classes for a teacher. Capped in height with its own scroll view: a
  /// campus can offer fifty of them, which would bury the Save button.
  List<Widget> _classSection() {
    return [
      const SizedBox(height: 16),
      Row(
        children: [
          const Expanded(child: _FieldLabel('Classes')),
          if (_selectedClasses.isNotEmpty)
            Text(
              '${_selectedClasses.length} selected',
              style: const TextStyle(fontSize: 12, color: kLabelGrey),
            ),
        ],
      ),
      if (_branchId == null)
        const Text(
          'Pick a campus first — a class belongs to one.',
          style: TextStyle(fontSize: 13, color: kLabelGrey),
        )
      else if (_loadingClasses)
        const LinearProgressIndicator(minHeight: 2)
      else if (_classesError != null)
        Text(
          _classesError!,
          style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
        )
      else if (_classes.isEmpty)
        const Text(
          'This campus has no classes yet, so there is nothing to assign.',
          style: TextStyle(fontSize: 13, color: kLabelGrey),
        )
      else
        Container(
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE2E4EC)),
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: SingleChildScrollView(
            child: ClassPicker(
              classes: _classes,
              selected: _selectedClasses,
              enabled: !_saving,
              onToggle: (id, checked) => setState(() {
                if (checked) {
                  _selectedClasses.add(id);
                } else {
                  _selectedClasses.remove(id);
                }
                _error = null;
              }),
            ),
          ),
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
