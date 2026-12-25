import 'package:flutter/material.dart';

import '../models/coordinator_dashboard.dart';
import '../services/auth_service.dart';
import '../services/coordinator_dashboard_service.dart';
import '../services/network_retry.dart';
import '../services/notification_service.dart';
import '../services/observation_task_service.dart';
import '../theme.dart';
import '../widgets/assignment_sheets.dart';
import 'notifications_screen.dart';
import 'observations_screen.dart';
import 'profile_screen.dart';
import 'user_management_screen.dart';

const _ink = Color(0xFF1A1D26);

String _formatToday(DateTime d) {
  const days = [
    'MONDAY',
    'TUESDAY',
    'WEDNESDAY',
    'THURSDAY',
    'FRIDAY',
    'SATURDAY',
    'SUNDAY',
  ];
  const months = [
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
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
}

class CoordinatorDashboard extends StatefulWidget {
  const CoordinatorDashboard({super.key});

  @override
  State<CoordinatorDashboard> createState() => _CoordinatorDashboardState();
}

class _CoordinatorDashboardState extends State<CoordinatorDashboard> {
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
      // the failure properly if the coordinator opens it.
    }
  }

  Widget _body() {
    if (_tab == 0) {
      return _DashboardBody(onOpenObservations: () => setState(() => _tab = 1));
    }
    if (_tab == 1) return const ObservationsScreen();
    if (_tab == 2) {
      return NotificationsScreen(
        onUnreadChanged: (count) {
          if (mounted && count != _unread) setState(() => _unread = count);
        },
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
              icon: Icon(Icons.home_outlined), label: 'Home'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.assignment_outlined), label: 'Observations'),
          BottomNavigationBarItem(
            icon: Badge.count(
              count: _unread,
              isLabelVisible: _unread > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
            label: 'Alerts',
          ),
          const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline), label: 'Profile'),
        ],
      ),
    );
  }
}

class _DashboardBody extends StatefulWidget {
  const _DashboardBody({required this.onOpenObservations});

  final VoidCallback onOpenObservations;

  @override
  State<_DashboardBody> createState() => _DashboardBodyState();
}

class _DashboardBodyState extends State<_DashboardBody> {
  late Future<CoordinatorDashboardData> _future = _firstLoad();

  Future<CoordinatorDashboardData> _load({RetryStatusCallback? onStatus}) =>
      CoordinatorDashboardService.instance.fetch(onStatus: onStatus);

  /// Shown under the spinner while the first load is riding out a cold start.
  String? _status;

  /// The first call this screen makes to the backend, and the only one that
  /// waits for a sleeping free-tier server. A refresh keeps failing fast.
  Future<CoordinatorDashboardData> _firstLoad() async {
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

  Future<void> _openUserManagement() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const UserManagementScreen()),
    );
    // Staff changes move the teacher/observer counts on the dashboard.
    await _refresh();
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

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kNavy,
      onRefresh: _refresh,
      child: FutureBuilder<CoordinatorDashboardData>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final isLoading =
              snapshot.connectionState == ConnectionState.waiting && data == null;

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(data: data),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: _ActionCard(
                          icon: Icons.group_outlined,
                          tint: const Color(0xFFF1ECFF),
                          accent: const Color(0xFF6B4FD0),
                          title: 'User Management',
                          subtitle: 'Add · edit · assign',
                          onTap: _openUserManagement,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ActionCard(
                          icon: Icons.description_outlined,
                          tint: const Color(0xFFE9F0FF),
                          accent: const Color(0xFF2F5FD0),
                          title: 'All Observations',
                          subtitle: 'Review & follow up',
                          onTap: widget.onOpenObservations,
                        ),
                      ),
                    ],
                  ),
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
                  const _SectionTitle('Campus Overview'),
                  if (data.campuses.isEmpty)
                    const _StateBlock(
                      child: _EmptyState('No campuses have been set up yet.'),
                    )
                  else
                    for (final campus in data.campuses)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: _CampusCard(campus: campus),
                      ),
                  const _SectionTitle('Observer Assignments'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: _Assignments(
                      campuses: data.campuses,
                      onChanged: _refresh,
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
  const _Header({required this.data});

  final CoordinatorDashboardData? data;

  String get _subtitle {
    final campuses = data?.campuses.length;
    if (campuses == null) return 'Classroom Observation';
    if (campuses == 0) return 'Classroom Observation · No campuses yet';
    return 'Classroom Observation · '
        '$campuses ${campuses == 1 ? 'campus' : 'campuses'}';
  }

  List<({String value, String label})> get _tiles {
    final stats = data?.stats;
    String value(int Function(CoordinatorStats s) pick) =>
        stats == null ? '—' : '${pick(stats)}';

    return [
      (value: value((s) => s.teachers), label: 'Total Teachers'),
      (value: value((s) => s.observers), label: 'Total Observers'),
      (value: value((s) => s.observations), label: 'Total Observations'),
      (value: value((s) => s.pending), label: 'Pending'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final name = AuthService.instance.user?.name ?? 'Coordinator';
    final tiles = _tiles;

    return Container(
      width: double.infinity,
      color: kNavy,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 16, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatToday(DateTime.now()),
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _subtitle,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: _StatTile(stat: tiles[i])),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 2; i < 4; i++) ...[
                if (i > 2) const SizedBox(width: 12),
                Expanded(child: _StatTile(stat: tiles[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});

  final ({String value, String label}) stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stat.value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            stat.label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.tint,
    required this.accent,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final Color tint;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: kLabelGrey),
          ),
        ],
      ),
    );

    if (onTap == null) return card;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: card,
    );
  }
}

class _CampusCard extends StatelessWidget {
  const _CampusCard({required this.campus});

  final CampusOverview campus;

  @override
  Widget build(BuildContext context) {
    final counts = campus.observations;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      campus.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      campus.gradeRange ?? 'No classes yet',
                      style: const TextStyle(fontSize: 12, color: kLabelGrey),
                    ),
                  ],
                ),
              ),
              _Badge(text: campus.statusLabel, pending: campus.hasPending),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _CampusStat(value: counts.total, label: 'Observations'),
              _CampusStat(value: campus.teachers, label: 'Teachers'),
              _CampusStat(
                value: campus.observers,
                label: campus.observers == 1 ? 'Observer' : 'Observers',
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: counts.progress,
              minHeight: 5,
              backgroundColor: const Color(0xFFE8EAF1),
              valueColor: const AlwaysStoppedAnimation(kNavy),
            ),
          ),
        ],
      ),
    );
  }
}

class _CampusStat extends StatelessWidget {
  const _CampusStat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: kLabelGrey)),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.pending});

  final String text;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: pending ? const Color(0xFFFDF3D9) : const Color(0xFFE7F7EF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: pending ? const Color(0xFF9A7412) : const Color(0xFF1E7A4F),
        ),
      ),
    );
  }
}

class _Assignments extends StatefulWidget {
  const _Assignments({required this.campuses, required this.onChanged});

  final List<CampusOverview> campuses;

  /// Reloads the dashboard after an assignment is created, reassigned or
  /// removed.
  final Future<void> Function() onChanged;

  @override
  State<_Assignments> createState() => _AssignmentsState();
}

class _AssignmentsState extends State<_Assignments> {
  int _selected = 0;

  @override
  void didUpdateWidget(_Assignments oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A refresh can return fewer campuses than the one currently selected.
    if (_selected >= widget.campuses.length) _selected = 0;
  }

  Future<void> _newAssignment(String campusId) async {
    final created = await showNewAssignmentSheet(
      context,
      initialCampusId: campusId,
    );
    if (created != true) return;

    await widget.onChanged();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assignment created')),
      );
    }
  }

  Future<void> _reassign(String campusId, ObserverAssignment assignment) async {
    final changed = await showReassignSheet(
      context,
      campusId: campusId,
      taskId: assignment.id!,
      assignment: assignment,
    );
    if (changed != true) return;

    await widget.onChanged();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assignment updated')),
      );
    }
  }

  Future<void> _delete(ObserverAssignment assignment) async {
    // The tile reports a draft as not started, so this is the only place the
    // coordinator learns there are notes to lose.
    final warning = assignment.hasDraft
        ? '\n\n${assignment.observerName} has started writing this up. '
            'Removing the assignment discards their unfinished notes.'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove assignment?'),
        content: Text(
          '${assignment.observerName} will no longer be asked to observe '
          '${assignment.teacherName} (${assignment.classLabel}), and the alert '
          'raised for it is removed too.$warning',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style:
                TextButton.styleFrom(foregroundColor: const Color(0xFFC0392B)),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ObservationTaskService.instance.remove(assignment.id!);
      await widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${assignment.observerName} is no longer assigned'),
          ),
        );
      }
    } catch (e) {
      // Refused once the write-up has been submitted, which the coordinator
      // cannot see from here — so the reason has to be shown.
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = widget.campuses;
    if (campuses.isEmpty) {
      return const _EmptyState('No observer assignments yet.');
    }

    final campus = campuses[_selected.clamp(0, campuses.length - 1)];

    return Column(
      children: [
        if (campuses.length > 1)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFE6E9F2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                for (var i = 0; i < campuses.length; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selected = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _selected == i ? Colors.white : null,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          campuses[i].name,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _selected == i ? kNavy : kLabelGrey,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (campus.assignments.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: _EmptyState('No observer assignments for ${campus.name} yet.'),
          )
        else
          for (final assignment in campus.assignments)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _AssignmentTile(
                assignment: assignment,
                // Only an assignment can be moved or cancelled; an observation
                // the observer raised alone has no task behind it.
                onReassign: assignment.selfInitiated
                    ? null
                    : () => _reassign(campus.id, assignment),
                onDelete: assignment.selfInitiated
                    ? null
                    : () => _delete(assignment),
              ),
            ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: () => _newAssignment(campus.id),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New Assignment'),
          style: OutlinedButton.styleFrom(
            foregroundColor: kNavy,
            minimumSize: const Size.fromHeight(46),
            side: const BorderSide(color: Color(0xFFD8DDEA)),
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _AssignmentTile extends StatelessWidget {
  const _AssignmentTile({
    required this.assignment,
    required this.onReassign,
    required this.onDelete,
  });

  final ObserverAssignment assignment;

  /// Null disables the action — there is no assignment to hand over or cancel.
  final VoidCallback? onReassign;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return _Card(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFE9F0FF),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.menu_book_outlined,
                size: 18, color: Color(0xFF2F5FD0)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${assignment.classLabel} — ${assignment.teacherName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${assignment.observerName} · ${assignment.status.label}',
                  style: const TextStyle(fontSize: 12, color: kLabelGrey),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onReassign,
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFFEDF1FA),
              foregroundColor: kNavy,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Reassign'),
          ),
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 18),
            color: const Color(0xFFE04B4B),
            tooltip: 'Remove assignment',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w800,
          color: _ink,
        ),
      ),
    );
  }
}

/// Centred slot for the loading / error / empty states, sized so the scroll
/// view still fills enough of the screen for pull-to-refresh to feel natural.
class _StateBlock extends StatelessWidget {
  const _StateBlock({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 48),
      child: Center(child: child),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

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
        const SizedBox(height: 16),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13, color: kLabelGrey),
    );
  }
}

/// White rounded surface shared by every card on the dashboard.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EAF1)),
      ),
      child: child,
    );
  }
}
