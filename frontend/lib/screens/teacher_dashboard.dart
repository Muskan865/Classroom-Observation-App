import 'package:flutter/material.dart';

import '../models/app_notification.dart';
import '../models/teacher_dashboard.dart';
import '../services/auth_service.dart';
import '../services/network_retry.dart';
import '../services/notification_service.dart';
import '../services/teacher_dashboard_service.dart';
import '../theme.dart';
import 'notifications_screen.dart';
import 'observation_detail_screen.dart';
import 'profile_screen.dart';
import 'subject_observations_screen.dart';
import 'teacher_observations_screen.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

const _totalTile = Color(0xFF2A4BA0);
const _pendingTile = Color(0xFF4A5468);
const _reviewedTile = Color(0xFF17607D);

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

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}

class TeacherDashboard extends StatefulWidget {
  const TeacherDashboard({super.key});

  @override
  State<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends State<TeacherDashboard> {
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
      // the failure properly if the teacher opens it.
    }
  }

  /// Every alert a teacher receives hangs off an observation — a write-up
  /// submitted to them, or a reply on one — so tapping opens it. One that
  /// carries no observation is left as mark-as-read.
  ///
  /// Nothing is refreshed here: returning to Home replaces this tab's widget,
  /// which reloads the dashboard and its counts on its own.
  Future<void> _openNotification(AppNotification notification) async {
    final observationId = notification.observationId;
    if (observationId == null) return;

    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ObservationDetailScreen(observationId: observationId),
      ),
    );
  }

  Widget _body() {
    if (_tab == 0) {
      return _DashboardBody(onOpenObservations: () => setState(() => _tab = 1));
    }
    if (_tab == 1) return const TeacherObservationsScreen();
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

class _DashboardBody extends StatefulWidget {
  const _DashboardBody({required this.onOpenObservations});

  final VoidCallback onOpenObservations;

  @override
  State<_DashboardBody> createState() => _DashboardBodyState();
}

class _DashboardBodyState extends State<_DashboardBody> {
  late Future<TeacherDashboardData> _future = _firstLoad();

  Future<TeacherDashboardData> _load({RetryStatusCallback? onStatus}) =>
      TeacherDashboardService.instance.fetch(onStatus: onStatus);

  /// Shown under the spinner while the first load is riding out a cold start.
  String? _status;

  /// The first call this screen makes to the backend, and the only one that
  /// waits for a sleeping free-tier server. A refresh keeps failing fast.
  Future<TeacherDashboardData> _firstLoad() async {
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
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  Future<void> _open(TeacherObservation observation) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            ObservationDetailScreen(observationId: observation.observationId),
      ),
    );
    if (changed == true && mounted) await _refresh();
  }

  Future<void> _openSubject(TeacherSubject subject) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SubjectObservationsScreen(subject: subject),
      ),
    );
    if (changed == true && mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: kNavy,
      onRefresh: _refresh,
      child: FutureBuilder<TeacherDashboardData>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          final isLoading =
              snapshot.connectionState == ConnectionState.waiting &&
              data == null;

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(data: data),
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
                  // Named for what the teacher owes, not for the observation's
                  // state: "Pending Review" reads as though someone else still
                  // has to look at it, when the wait is on them.
                  const _SectionLabel('Awaiting your response'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: _PendingReview(
                      observations: data.pendingReview,
                      total: data.stats.total,
                      onSeeAll: widget.onOpenObservations,
                      onOpen: _open,
                    ),
                  ),
                  const _SectionLabel('My Subjects'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    child: _SubjectGrid(
                      subjects: data.subjects,
                      onOpen: _openSubject,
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

  final TeacherDashboardData? data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name = AuthService.instance.user?.name ?? 'there';
    final firstName = name.split(' ').first;

    final stats = data?.stats;
    String value(int Function(TeacherStats s) pick) =>
        stats == null ? '—' : '${pick(stats)}';

    return Container(
      width: double.infinity,
      color: kNavy,
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 16,
        16,
        22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatToday(now),
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_greeting(now)}, $firstName 👋',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            data?.campusLabel ?? 'Classroom Observation',
            style: const TextStyle(fontSize: 13, color: Color(0xFFA9C6F2)),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  value: value((s) => s.total),
                  label: 'Total',
                  tint: _totalTile,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  value: value((s) => s.pending),
                  label: 'Pending',
                  tint: _pendingTile,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  value: value((s) => s.reviewed),
                  label: 'Reviewed',
                  tint: _reviewedTile,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.tint,
  });

  final String value;
  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

/// Either the "nothing pending" reassurance or the observations still waiting
/// on the teacher, capped so the dashboard does not turn into the full list.
class _PendingReview extends StatelessWidget {
  const _PendingReview({
    required this.observations,
    required this.total,
    required this.onSeeAll,
    required this.onOpen,
  });

  static const _maxShown = 3;

  final List<TeacherObservation> observations;

  /// Everything shared with the teacher so far. Nothing pending out of none
  /// at all is not the same news as nothing pending out of several.
  final int total;
  final VoidCallback onSeeAll;
  final ValueChanged<TeacherObservation> onOpen;

  @override
  Widget build(BuildContext context) {
    if (observations.isEmpty) {
      final reviewed = total > 0;

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: reviewed ? const Color(0xFFE7F7EF) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: reviewed ? const Color(0xFFC6E9D8) : _border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              reviewed ? Icons.check_circle_outline : Icons.inbox_outlined,
              size: 20,
              color: reviewed ? const Color(0xFF1E7A4F) : kLabelGrey,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                reviewed
                    ? 'All observations reviewed — nothing pending'
                    : 'No observations shared with you yet',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: reviewed ? const Color(0xFF1E7A4F) : kLabelGrey,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final shown = observations.take(_maxShown).toList(growable: false);
    final hidden = observations.length - shown.length;

    return Column(
      children: [
        for (final observation in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PendingCard(
              observation: observation,
              onTap: () => onOpen(observation),
            ),
          ),
        if (hidden > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: kNavy,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text('See all $hidden more'),
            ),
          ),
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.observation, required this.onTap});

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
                Icons.rate_review_outlined,
                size: 18,
                color: observation.status.accent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    observation.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${observation.gradeLevel} · ${observation.observerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: kLabelGrey),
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
                      Text(
                        'Observed ${observation.dateLabel}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: kLabelGrey,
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
    );
  }
}

class _SubjectGrid extends StatelessWidget {
  const _SubjectGrid({required this.subjects, required this.onOpen});

  final List<TeacherSubject> subjects;
  final ValueChanged<TeacherSubject> onOpen;

  @override
  Widget build(BuildContext context) {
    if (subjects.isEmpty) {
      return const _EmptyState('You have no classes assigned yet.');
    }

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
                    subject: left,
                    onTap: () => onOpen(left),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: right == null
                      ? const SizedBox.shrink()
                      : _SubjectCard(
                          subject: right,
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
  const _SubjectCard({required this.subject, required this.onTap});

  final TeacherSubject subject;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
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
              subject.subject,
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
              subject.gradeLevel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: kLabelGrey),
            ),
            const Spacer(),
            const SizedBox(height: 12),
            const Divider(height: 1, color: _border),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  subject.observationsLabel,
                  style: const TextStyle(fontSize: 11.5, color: kLabelGrey),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    subject.lastObservationLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: subject.lastObservationDate == null
                          ? kLabelGrey
                          : kNavy,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w700,
          color: kLabelGrey,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: kLabelGrey),
      ),
    );
  }
}
