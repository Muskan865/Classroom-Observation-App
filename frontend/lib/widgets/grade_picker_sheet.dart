import 'package:flutter/material.dart';

import '../models/observer_dashboard.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// "Select Class" — the grade the home screen is showing subject cards for.
///
/// Returns the chosen grade level, or null when dismissed. The list is the
/// observer's own [ObserverDashboardData.gradeGroups], so a grade they hold no
/// task in never appears.
Future<String?> showGradePickerSheet(
  BuildContext context, {
  required List<ObserverGradeView> grades,
  required String? selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (context) => _Sheet(
      title: 'SELECT CLASS',
      children: [
        for (final grade in grades)
          _GradeRow(
            grade: grade,
            selected: grade.gradeLevel == selected,
            onTap: () => Navigator.of(context).pop(grade.gradeLevel),
          ),
      ],
    ),
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: kPageBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              height: 4,
              width: 40,
              decoration: BoxDecoration(
                color: _border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w800,
              color: kLabelGrey,
            ),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
        ],
      ),
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({
    required this.grade,
    required this.selected,
    required this.onTap,
  });

  final ObserverGradeView grade;
  final bool selected;
  final VoidCallback onTap;

  /// "Grade 1" reads as "G1" in the badge; anything shorter stands as it is.
  String get _badge {
    final level = grade.gradeLevel;
    return level.startsWith('Grade ') ? 'G${level.substring(6)}' : level;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? const Color(0xFFEAF0FF) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Container(
                  height: 38,
                  width: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? kNavy : kPageBg,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    _badge,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : _ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        grade.gradeLevel,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        // "observed" counts subjects with at least one
                        // write-up, so a grade with none reads 0 rather than
                        // vanishing from the list.
                        '${grade.subjects.length} '
                        '${grade.subjects.length == 1 ? 'subject' : 'subjects'}'
                        ' · ${grade.observedCount} observed',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: kLabelGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  const Icon(Icons.check, size: 18, color: kNavy),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
