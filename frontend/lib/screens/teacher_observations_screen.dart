import 'package:flutter/material.dart';

import '../models/observation_summary.dart';
import '../models/teacher_dashboard.dart';
import '../services/teacher_dashboard_service.dart';
import '../theme.dart';
import 'observation_detail_screen.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// The teacher's own observations. Read-only, and scoped by the backend to
/// their class postings — hence no campus filter and no teacher search.
///
/// Only the two statuses a teacher can see are offered as filters; the
/// observer's drafts never reach this list.
const _filterable = [
  ObservationStatus.submitted,
  ObservationStatus.acknowledged,
];

class TeacherObservationsScreen extends StatefulWidget {
  const TeacherObservationsScreen({super.key});

  @override
  State<TeacherObservationsScreen> createState() =>
      _TeacherObservationsScreenState();
}

class _TeacherObservationsScreenState extends State<TeacherObservationsScreen> {
  late Future<List<TeacherObservation>> _future = _load();

  ObservationStatus? _status;

  Future<List<TeacherObservation>> _load() =>
      TeacherDashboardService.instance.observations(status: _status);

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  void _select(ObservationStatus? status) {
    setState(() {
      _status = status;
      _future = _load();
    });
  }

  /// Acknowledging or commenting changes what the list shows, so a detail
  /// screen that reports back a change triggers a reload.
  Future<void> _open(TeacherObservation observation) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            ObservationDetailScreen(observationId: observation.observationId),
      ),
    );
    if (changed == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopBar(status: _status, onSelected: _select),
        Expanded(
          child: RefreshIndicator(
            color: kNavy,
            onRefresh: _refresh,
            child: FutureBuilder<List<TeacherObservation>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return _Scrollable(
                    child: Column(
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          size: 32,
                          color: kLabelGrey,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${snapshot.error}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            color: kLabelGrey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  );
                }

                final results = snapshot.data ?? const <TeacherObservation>[];
                if (results.isEmpty) {
                  return _Scrollable(
                    child: Text(
                      _status == null
                          ? 'No observations have been shared with you yet.'
                          : 'No ${_status!.label.toLowerCase()} observations.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, color: kLabelGrey),
                    ),
                  );
                }

                return ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: results.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          '${results.length} '
                          '${results.length == 1 ? 'observation' : 'observations'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kLabelGrey,
                          ),
                        ),
                      );
                    }

                    final observation = results[i - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ObservationCard(
                        observation: observation,
                        onTap: () => _open(observation),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.status, required this.onSelected});

  final ObservationStatus? status;
  final ValueChanged<ObservationStatus?> onSelected;

  @override
  Widget build(BuildContext context) {
    final chips = <({String label, bool selected, VoidCallback onTap})>[
      (label: 'All', selected: status == null, onTap: () => onSelected(null)),
      for (final value in _filterable)
        (
          label: value.label,
          selected: status == value,
          onTap: () => onSelected(value),
        ),
    ];

    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 12,
        16,
        12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'My Observations',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final chip in chips)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: chip.onTap,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: chip.selected ? kNavy : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: chip.selected ? kNavy : _border,
                        ),
                      ),
                      child: Text(
                        chip.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: chip.selected ? Colors.white : kLabelGrey,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({required this.observation, required this.onTap});

  final TeacherObservation observation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 36,
              width: 36,
              decoration: BoxDecoration(
                color: observation.status.tint,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                Icons.menu_book_outlined,
                size: 18,
                color: observation.status.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          observation.subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: kNavy,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _StatusBadge(status: observation.status),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    observation.gradeLevel,
                    style: const TextStyle(fontSize: 12.5, color: _ink),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_outlined,
                        size: 13,
                        color: kLabelGrey,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Observed ${observation.dateLabel}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: kLabelGrey,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Observer · ${observation.observerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ObservationStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: status.accent,
        ),
      ),
    );
  }
}

class _Scrollable extends StatelessWidget {
  const _Scrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Kept scrollable so pull-to-refresh still works when there is no list.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
      children: [child],
    );
  }
}
