import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/observation_summary.dart';
import '../models/observer_dashboard.dart';
import '../services/auth_service.dart';
import '../services/network_retry.dart';
import '../services/notification_service.dart';
import '../services/observer_dashboard_service.dart';
import '../theme.dart';
import '../widgets/grade_picker_sheet.dart';
import 'notifications_screen.dart';
import 'observation_history_screen.dart';
import 'observer_observation_detail_screen.dart';
import 'observer_observations_screen.dart';
import 'profile_screen.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// Header tints, matching the teacher dashboard so the three figures read as
/// distinct rather than one block of numbers.
const _totalTile = Color(0xFF2A4BA0);
const _pendingTile = Color(0xFF4A5468);
const _completedTile = Color(0xFF17607D);

const _days = [
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
  'SUNDAY',
];

const _monthNames = [
  'JANUARY',
  'FEBRUARY',
  'MARCH',
  'APRIL',
  'MAY',
  'JUNE',
  'JULY',
  'AUGUST',
  'SEPTEMBER',
  'OCTOBER',
  'NOVEMBER',
  'DECEMBER',
];

String _formatToday(DateTime d) =>
    '${_days[d.weekday - 1]}, ${d.day} ${_monthNames[d.month - 1]} ${d.year}';

/// The observer's shell. The stored role is `supervisor`; "Observer" is only
/// ever the wording shown to the user.
class ObserverDashboard extends StatefulWidget {
  const ObserverDashboard({super.key});

  @override
  State<ObserverDashboard> createState() => _ObserverDashboardState();
}

class _ObserverDashboardState extends State<ObserverDashboard> {
  int _tab = 0;

  /// Drives the badge on Alerts. Read once on open so the count is there
  /// before the tab is ever visited, then kept in step by the notifications
  /// screen itself rather than by polling.
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    try {
      final feed = await NotificationService.instance.fetch();
      if (mounted) setState(() => _unread = feed.unreadCount);
    } catch (_) {
      // A badge is not worth surfacing an error for; the Alerts tab reports
      // the failure properly if the observer opens it.
    }
  }

  /// Bumped when something opened from another tab changed the data, which
  /// gives the home body a new key and so a fresh load next time it is shown.
  int _homeEpoch = 0;

  /// Opens whatever a notification refers to.
  ///
  /// An alert about an existing write-up opens it, since reading a reply is not
  /// starting anything (`comment_added`, `observation_acknowledged`). One that
  /// names only a task is work still to be written, so it lands on the class's
  /// history instead — the same route a subject card takes, so an assignment
  /// cannot be started without seeing what came before it.
  ///
  /// The reference decides, not the type, and the order matters: the
  /// observation-bound types carry a task id as well.
  Future<void> _openNotification(AppNotification notification) async {
    final observationId = notification.observationId;
    if (observationId != null) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) =>
              ObserverObservationDetailScreen(observationId: observationId),
        ),
      );
      return;
    }

    final taskId = notification.taskId;
    if (taskId == null) return;

    // The alert carries only an id, so the class behind it is looked up in the
    // dashboard the task belongs to.
    final ObserverDashboardData data;
    try {
      data = await ObserverDashboardService.instance.fetch();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
      return;
    }

    if (!mounted) return;

    ObserverTask? match;
    for (final group in data.gradeGroups) {
      for (final task in group.tasks) {
        if (task.id == taskId) match = task;
      }
    }

    if (match == null) {
      // Reassigned, or its observation was deleted along with the task.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That assignment is no longer yours.')),
      );
      return;
    }

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ObservationHistoryScreen(
          campusClass: data.campusClassFor(match!),
        ),
      ),
    );
    if (changed == true && mounted) setState(() => _homeEpoch++);
  }

  Widget _body() {
    if (_tab == 0) {
      return _HomeBody(
        key: ValueKey(_homeEpoch),
        onOpenObservations: () => setState(() => _tab = 1),
      );
    }
    if (_tab == 1) return const ObserverObservationsScreen();
    if (_tab == 2) {
      return NotificationsScreen(
        onUnreadChanged: (count) {
          if (mounted && count != _unread) setState(() => _unread = count);
        },
        onOpen: _openNotification,
      );
    }
    return const ProfileScreen();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _body(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: kNavy,
        unselectedItemColor: kLabelGrey,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.assignment_outlined),
            label: 'Observations',
          ),
          BottomNavigationBarItem(
            icon: Badge.count(
              count: _unread,
              isLabelVisible: _unread > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
            label: 'Alerts',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _HomeBody extends StatefulWidget {
  const _HomeBody({super.key, required this.onOpenObservations});

  final VoidCallback onOpenObservations;

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> {
  late Future<ObserverDashboardData> _future = _firstLoad();

  /// The last response, kept so a handler can read the roster without waiting
  /// on the future again.
  ObserverDashboardData? _dashboard;

  /// Which grade the subject cards are showing. Null until the first response
  /// arrives, then the first group; kept across reloads while that grade still
  /// exists, so saving a draft does not bounce the observer back to PG.
  String? _grade;

  Future<ObserverDashboardData> _load({RetryStatusCallback? onStatus}) async {
    final data = await ObserverDashboardService.instance.fetch(
      onStatus: onStatus,
    );
    _dashboard = data;
    return data;
  }

  /// Shown under the spinner while the first load is riding out a cold start.
  String? _status;

  /// The first call this screen makes to the backend, and the only one that
  /// waits for a sleeping free-tier server. A refresh keeps failing fast.
  Future<ObserverDashboardData> _firstLoad() async {
    try {
      return await _load(
        onStatus: (retry) {
          if (mounted) setState(() => _status = retry.message);
        },
      );
    } finally {
      // Guarded so the common no-retry path never rebuilds, which also keeps
      // this off the build phase that first evaluates `_future`.
      if (mounted && _status != null) setState(() => _status = null);
    }
  }

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    // A failure is rendered by the builder below, so it is absorbed here to
    // let the pull-to-refresh spinner settle.
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  /// The grade being shown. Drawn from the campus roster rather than from the
  /// work rows, so a grade with nothing observed still appears.
  ObserverGradeView? _selectedGrade(ObserverDashboardData data) {
    final grades = data.gradeViews;
    if (grades.isEmpty) return null;
    for (final grade in grades) {
      if (grade.gradeLevel == _grade) return grade;
    }
    return grades.first;
  }

  Future<void> _pickGrade(ObserverDashboardData data) async {
    final picked = await showGradePickerSheet(
      context,
      grades: data.gradeViews,
      selected: _selectedGrade(data)?.gradeLevel,
    );
    if (picked != null && mounted) setState(() => _grade = picked);
  }

  /// Everything on this screen leads to a class's history, never straight to a
  /// write-up: the history view is the only place an observation is started,
  /// so Home cannot short-circuit past it.
  Future<void> _openHistoryFor(ObserverCampusClass campusClass) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ObservationHistoryScreen(campusClass: campusClass),
      ),
    );
    if (changed == true && mounted) await _refresh();
  }

  Future<void> _openHistory(ObserverSubjectView subject) =>
      _openHistoryFor(subject.campusClass);

  /// An Action Required row names a task, not a class, so it is resolved back
  /// to its roster entry before opening the history.
  Future<void> _openTask(ObserverTask task) async {
    final data = _dashboard;
    if (data == null) return;
    await _openHistoryFor(data.campusClassFor(task));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kNavy,
      onRefresh: _refresh,
      child: FutureBuilder<ObserverDashboardData>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final isLoading =
              snapshot.connectionState == ConnectionState.waiting &&
              data == null;
          final grade = data == null ? null : _selectedGrade(data);

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(
                  data: data,
                  grade: grade,
                  onPickGrade: data == null ? null : () => _pickGrade(data),
                ),
                if (isLoading)
                  _StateBlock(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        // Set only while the cold-start retry is waiting on a
                        // sleeping backend, so an unusually long first load
                        // explains itself instead of looking hung.
                        if (_status != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _status!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: kLabelGrey,
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else if (snapshot.hasError)
                  _StateBlock(
                    child: _ErrorState(
                      message: '${snapshot.error}',
                      onRetry: _refresh,
                    ),
                  )
                else if (data != null) ...[
                  _SectionLabel(
                    'Action Required',
                    trailing: data.actionRequired.isEmpty
                        ? null
                        : '${data.actionRequired.length} to write up',
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: _ActionRequired(
                      tasks: data.actionRequired,
                      onOpen: _openTask,
                      onSeeAll: widget.onOpenObservations,
                    ),
                  ),
                  if (grade != null) ...[
                    _SectionLabel('${grade.gradeLevel} — Subjects'),
                    Padding(
                      // No floating button below any more, so the bottom
                      // padding is just breathing room.
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      child: _SubjectGrid(
                        subjects: grade.subjects,
                        onOpen: _openHistory,
                      ),
                    ),
                  ] else
                    const _StateBlock(
                      child: Text(
                        'No classes have been assigned to you yet.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: kLabelGrey),
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.data,
    required this.grade,
    required this.onPickGrade,
  });

  final ObserverDashboardData? data;
  final ObserverGradeView? grade;
  final VoidCallback? onPickGrade;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name = AuthService.instance.user?.name ?? 'there';
    final stats = data?.stats;

    return Container(
      width: double.infinity,
      color: kNavy,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 18, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatToday(now),
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Hello, $name 👋',
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Observer · ${data?.campusLabel ?? 'Classroom Observation'}',
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  value: stats?.total,
                  label: 'Total',
                  color: _totalTile,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  value: stats?.pending,
                  label: 'Pending',
                  color: _pendingTile,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  value: stats?.completed,
                  label: 'Completed',
                  color: _completedTile,
                ),
              ),
            ],
          ),
          if (grade != null) ...[
            const SizedBox(height: 14),
            Material(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onPickGrade,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.menu_book_outlined,
                          size: 17, color: Colors.white),
                      const SizedBox(width: 10),
                      Text(
                        grade!.gradeLevel,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '· ${grade!.subjects.length} '
                          '${grade!.subjects.length == 1 ? 'subject' : 'subjects'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.color,
  });

  final int? value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value?.toString() ?? '—',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: const TextStyle(
                fontSize: 10.5,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w800,
                color: kLabelGrey,
              ),
            ),
          ),
          if (trailing != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: ObservationStatus.draft.tint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                trailing!,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: ObservationStatus.draft.accent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionRequired extends StatelessWidget {
  const _ActionRequired({
    required this.tasks,
    required this.onOpen,
    required this.onSeeAll,
  });

  final List<ObserverTask> tasks;
  final ValueChanged<ObserverTask> onOpen;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ObservationStatus.acknowledged.tint,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCDEEDC)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 20,
              color: ObservationStatus.acknowledged.accent,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'All assigned observations are written up.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: ObservationStatus.acknowledged.accent,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Only the first few, with the Observations tab as the way to the rest.
    final shown = tasks.take(3).toList(growable: false);

    return Column(
      children: [
        for (final task in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ObserverTaskCard(task: task, onTap: () => onOpen(task)),
          ),
        if (tasks.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: kNavy,
                padding: EdgeInsets.zero,
                textStyle:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              child: Text('See all ${tasks.length}'),
            ),
          ),
      ],
    );
  }
}

class _SubjectGrid extends StatelessWidget {
  const _SubjectGrid({required this.subjects, required this.onOpen});

  /// Every class in the grade, already annotated with its observation count —
  /// including the ones at zero, which is why nothing is filtered here.
  final List<ObserverSubjectView> subjects;
  final ValueChanged<ObserverSubjectView> onOpen;

  @override
  Widget build(BuildContext context) {
    if (subjects.isEmpty) {
      return const Text(
        'No subjects are posted for this grade.',
        style: TextStyle(fontSize: 13, color: kLabelGrey),
      );
    }

    // Paired rows rather than a GridView: the cards then size to their own
    // content instead of being stretched to a fixed aspect ratio, which is
    // what keeps them compact. IntrinsicHeight squares up the pair.
    final rows = <Widget>[];
    for (var i = 0; i < subjects.length; i += 2) {
      final left = subjects[i];
      final right = i + 1 < subjects.length ? subjects[i + 1] : null;

      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _SubjectCard(
                    entry: left,
                    onTap: () => onOpen(left),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: right == null
                      ? const SizedBox.shrink()
                      : _SubjectCard(
                          entry: right,
                          onTap: () => onOpen(right),
                        ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(children: rows);
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({required this.entry, required this.onTap});

  final ObserverSubjectView entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 38,
                width: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9F0FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.menu_book_outlined,
                  size: 20,
                  color: Color(0xFF2F5FD0),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                entry.subject,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                // The grade is already the section heading, so the second line
                // names the teacher instead.
                entry.teacherName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: kLabelGrey),
              ),
              const Spacer(),
              const SizedBox(height: 12),
              const Divider(height: 1, color: _border),
              const SizedBox(height: 10),
              // Total is campus-wide; the other two are this observer's own.
              Row(
                children: [
                  Text(
                    entry.totalLabel,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      entry.lastObservationLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: entry.lastObservationDate == null
                            ? kLabelGrey
                            : kNavy,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${entry.mineLabel} · ${entry.pendingLabel}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: kLabelGrey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StateBlock extends StatelessWidget {
  const _StateBlock({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 56),
      child: Center(child: child),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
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
