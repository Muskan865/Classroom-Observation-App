import 'package:flutter/material.dart';

import '../models/observation_summary.dart';
import '../models/observer_dashboard.dart';
import '../services/observer_dashboard_service.dart';
import '../theme.dart';
import '../widgets/observer_status_label.dart';
import 'observation_history_screen.dart';
import 'observation_route.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// Every task assigned to this observer, searchable and filterable.
///
/// The dashboard response already carries the whole set — one observer, one
/// campus — so searching and filtering happen in memory. The coordinator's
/// equivalent queries the API on every change because it spans both campuses
/// and every observer; here that round trip would buy nothing.
class ObserverObservationsScreen extends StatefulWidget {
  const ObserverObservationsScreen({super.key});

  @override
  State<ObserverObservationsScreen> createState() =>
      _ObserverObservationsScreenState();
}

class _ObserverObservationsScreenState
    extends State<ObserverObservationsScreen> {
  final _searchController = TextEditingController();

  late Future<ObserverDashboardData> _future = _load();

  String _search = '';
  ObservationStatus? _status;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<ObserverDashboardData> _load() =>
      ObserverDashboardService.instance.fetch();

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  /// Newest first, matching the order the dashboard groups arrive in.
  List<ObserverTask> _tasksOf(ObserverDashboardData data) {
    final tasks = [
      for (final group in data.gradeGroups) ...group.tasks,
    ]..sort((a, b) => b.date.compareTo(a.date));

    final query = _search.trim().toLowerCase();

    return [
      for (final task in tasks)
        if ((_status == null || task.status == _status) &&
            (query.isEmpty ||
                task.teacherName.toLowerCase().contains(query) ||
                task.gradeLevel.toLowerCase().contains(query) ||
                task.subject.toLowerCase().contains(query)))
          task,
    ];
  }

  /// Opens the row.
  ///
  /// A row with nothing written yet would *create* an observation, and starting
  /// one always goes through the class's history first — the same rule Home
  /// follows, so this list cannot be used as a shortcut past it. A row that
  /// already has a write-up opens straight into it, since continuing a draft or
  /// reading a submitted one starts nothing.
  Future<void> _open(ObserverDashboardData data, ObserverTask task) async {
    final bool? changed;

    if (task.observationId == null) {
      changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => ObservationHistoryScreen(
            campusClass: data.campusClassFor(task),
          ),
        ),
      );
    } else {
      changed = await openObserverTask(context, task);
    }

    if (changed == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopBar(
          controller: _searchController,
          status: _status,
          onChanged: (value) => setState(() => _search = value),
          onStatusSelected: (status) => setState(() => _status = status),
        ),
        Expanded(
          child: RefreshIndicator(
            color: kNavy,
            onRefresh: _refresh,
            child: FutureBuilder<ObserverDashboardData>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return _Scrollable(
                    child: Column(
                      children: [
                        const Icon(Icons.cloud_off_outlined,
                            size: 32, color: kLabelGrey),
                        const SizedBox(height: 12),
                        Text(
                          '${snapshot.error}',
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(fontSize: 13, color: kLabelGrey),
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

                final data = snapshot.data!;
                final results = _tasksOf(data);
                if (results.isEmpty) {
                  return const _Scrollable(
                    child: Text(
                      'No observations match these filters.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: kLabelGrey),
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
                          '${results.length == 1 ? 'result' : 'results'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kLabelGrey,
                          ),
                        ),
                      );
                    }

                    final task = results[i - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ObserverTaskCard(
                        task: task,
                        onTap: () => _open(data, task),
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
  const _TopBar({
    required this.controller,
    required this.status,
    required this.onChanged,
    required this.onStatusSelected,
  });

  final TextEditingController controller;
  final ObservationStatus? status;
  final ValueChanged<String> onChanged;
  final ValueChanged<ObservationStatus?> onStatusSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Observations',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search teacher, grade or subject...',
              prefixIcon: const Icon(Icons.search, size: 20),
              fillColor: kPageBg,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              suffixIcon: controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          _ChipRow(
            chips: [
              (
                label: 'All',
                selected: status == null,
                onTap: () => onStatusSelected(null),
              ),
              for (final value in ObservationStatus.values)
                (
                  label: value.observerLabel,
                  selected: status == value,
                  onTap: () => onStatusSelected(value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.chips});

  final List<({String label, bool selected, VoidCallback onTap})> chips;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: chip.onTap,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
    );
  }
}

/// One task row. Shared with the home screen's Action Required list so both
/// read identically.
class ObserverTaskCard extends StatelessWidget {
  const ObserverTaskCard({
    super.key,
    required this.task,
    required this.onTap,
  });

  final ObserverTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 36,
                width: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFFEFF1F6),
                  shape: BoxShape.circle,
                ),
                child:
                    const Icon(Icons.person_outline, size: 18, color: kLabelGrey),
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
                            task.teacherName,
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: task.status.tint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            task.status.observerLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: task.status.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      task.classLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: _ink),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.event_outlined,
                            size: 13, color: kLabelGrey),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${task.dateCaption} ${task.dateLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 11.5, color: kLabelGrey),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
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
