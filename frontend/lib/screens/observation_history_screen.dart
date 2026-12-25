import 'package:flutter/material.dart';

import '../models/observable_class.dart';
import '../models/observer_class_history.dart';
import '../models/observer_dashboard.dart';
import '../services/observation_service.dart';
import '../theme.dart';
import '../widgets/observer_status_label.dart';
import 'observation_route.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// Every observation written for one class, newest first.
///
/// Reached by tapping a subject card. A class that has never been observed
/// still opens here — the list is empty and the screen offers to start one,
/// which keeps every card tap doing the same thing.
class ObservationHistoryScreen extends StatefulWidget {
  const ObservationHistoryScreen({super.key, required this.campusClass});

  /// The class whose card was tapped. Supplies the class assignment to load
  /// the history for — and, when one exists, the open assignment a new
  /// write-up should answer. A class with no assignment at all is fine: the
  /// observation is then raised on the observer's own initiative.
  final ObserverCampusClass campusClass;

  @override
  State<ObservationHistoryScreen> createState() =>
      _ObservationHistoryScreenState();
}

class _ObservationHistoryScreenState extends State<ObservationHistoryScreen> {
  late Future<ObserverClassHistory> _future = _load();

  /// Set when anything below writes, so the dashboard reloads on the way back.
  bool _changed = false;

  Future<ObserverClassHistory> _load() =>
      ObservationService.instance
          .classHistory(widget.campusClass.classAssignmentId);

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _openEntry(
    ObserverClassHistory history,
    ObserverClassObservation entry,
  ) async {
    final changed =
        await openHistoryEntry(context, history: history, entry: entry);
    if (changed == true && mounted) {
      _changed = true;
      await _refresh();
    }
  }

  Future<void> _startNew() async {
    // Routed as a class rather than a task: `openObservableClass` answers the
    // open assignment when there is one, and raises a self-initiated
    // observation when there is not.
    final klass = widget.campusClass;
    final changed = await openObservableClass(
      context,
      ObservableClass(
        id: klass.classAssignmentId,
        teacherName: klass.teacherName,
        subject: klass.subject,
        gradeLevel: klass.gradeLevel,
        academicYear: klass.academicYear,
        openTaskId: klass.openTaskId,
        dueDate: klass.openTaskDueDate,
      ),
    );
    if (changed == true && mounted) {
      _changed = true;
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
          title: FutureBuilder<ObserverClassHistory>(
            future: _future,
            builder: (context, snapshot) {
              final history = snapshot.data;
              final count = history?.observations.length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    history?.classLabel ??
                        '${widget.campusClass.gradeLevel} — '
                            '${widget.campusClass.subject}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    count == null
                        ? widget.campusClass.teacherName
                        : '$count ${count == 1 ? 'observation' : 'observations'}'
                            ' · newest first',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: kLabelGrey,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        body: RefreshIndicator(
          color: kNavy,
          onRefresh: _refresh,
          child: FutureBuilder<ObserverClassHistory>(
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
                        style: const TextStyle(fontSize: 13, color: kLabelGrey),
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

              final history = snapshot.data!;
              final entries = history.observations;

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  Text(
                    history.teacherName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: kNavy,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (entries.isEmpty)
                    const _EmptyState()
                  else
                    for (final entry in entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _HistoryCard(
                          entry: entry,
                          onTap: () => _openEntry(history, entry),
                        ),
                      ),

                  // Always offered: an observer can write a fresh observation
                  // for any class on their campus, so this is no longer
                  // conditional on an unstarted assignment existing.
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _startNew,
                    icon: const Icon(Icons.add, size: 20),
                    label: Text(
                      widget.campusClass.openTaskId == null
                          ? 'New Observation'
                          : 'Start Assigned Observation',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.onTap});

  final ObserverClassObservation entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = entry.preview;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Row(
                  children: [
                    const Icon(Icons.event_outlined,
                        size: 14, color: kLabelGrey),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        entry.dateLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ),
                    Text(
                      entry.status.observerLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: entry.status.accent,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: _border),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A class is observed by whoever is free, so an entry may
                    // be a colleague's — say whose it is either way.
                    Row(
                      children: [
                        Icon(
                          entry.isOwn
                              ? Icons.person_outline
                              : Icons.group_outlined,
                          size: 13,
                          color: kLabelGrey,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            entry.isOwn
                                ? 'You'
                                : entry.observerName.isEmpty
                                    ? 'Another observer'
                                    : entry.observerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  entry.isOwn ? FontWeight.w700 : FontWeight.w600,
                              color: entry.isOwn ? kNavy : kLabelGrey,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (preview == null)
                      const Text(
                        'Nothing written yet.',
                        style: TextStyle(fontSize: 12.5, color: kLabelGrey),
                      )
                    else
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: _ink,
                        ),
                      ),
                    if (entry.commentCount > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.chat_bubble_outline,
                              size: 13, color: Color(0xFF1E7A4F)),
                          const SizedBox(width: 6),
                          Text(
                            '${entry.commentCount} '
                            '${entry.commentCount == 1 ? 'response' : 'responses'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E7A4F),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(Icons.assignment_outlined, size: 34, color: kLabelGrey),
          SizedBox(height: 12),
          Text(
            'No observations yet',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Observations you write for this class will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: kLabelGrey),
          ),
        ],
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
