import 'package:flutter/material.dart';

import '../models/managed_user.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);

/// Grouped checkbox list of a campus's classes, shared by the user form — where
/// a teacher's first classes are picked — and the standalone Classes sheet.
///
/// Lays out as a plain column and never scrolls itself; the host decides how
/// much room it gets.
class ClassPicker extends StatelessWidget {
  const ClassPicker({
    super.key,
    required this.classes,
    required this.selected,
    required this.onToggle,
    this.enabled = true,
  });

  final List<TeacherClass> classes;
  final Set<String> selected;
  final void Function(String classId, bool checked) onToggle;
  final bool enabled;

  /// Grade order is the backend's — it sorts by grade then subject, so grouping
  /// in arrival order keeps PG ahead of Grade 1.
  List<({String grade, List<TeacherClass> options})> get _grades {
    final groups = <String, List<TeacherClass>>{};
    for (final option in classes) {
      (groups[option.gradeLevel] ??= []).add(option);
    }
    return [
      for (final entry in groups.entries)
        (grade: entry.key, options: entry.value),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in _grades) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Text(
              group.grade,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: kLabelGrey,
                letterSpacing: 0.3,
              ),
            ),
          ),
          for (final option in group.options)
            CheckboxListTile(
              value: selected.contains(option.id),
              onChanged: enabled
                  ? (checked) => onToggle(option.id, checked == true)
                  : null,
              title: Text(
                option.subject,
                style: const TextStyle(fontSize: 14, color: _ink),
              ),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: kNavy,
              visualDensity: VisualDensity.compact,
            ),
        ],
      ],
    );
  }
}
