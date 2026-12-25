import 'package:flutter/material.dart';

import '../models/observation_summary.dart';
import '../models/teacher_dashboard.dart';
import '../services/teacher_dashboard_service.dart';
import '../theme.dart';
import 'observation_detail_screen.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

const _pendingAccent = Color(0xFFB26A00);
const _doneAccent = Color(0xFF1E7A4F);

const _actionAccent = Color(0xFF6B4FD0);

class SubjectObservationsScreen extends StatefulWidget {
  const SubjectObservationsScreen({super.key, required this.subject});

  final TeacherSubject subject;

  @override
  State<SubjectObservationsScreen> createState() =>
      _SubjectObservationsScreenState();
}

class _SubjectObservationsScreenState extends State<SubjectObservationsScreen> {
  late Future<List<TeacherObservation>> _future = _load();

  bool _changed = false;

  Future<List<TeacherObservation>> _load() => TeacherDashboardService.instance
      .observations(classAssignmentId: widget.subject.id);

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
        body: Column(
          children: [
            FutureBuilder<List<TeacherObservation>>(
              future: _future,
              builder: (context, snapshot) => _Header(
                subject: widget.subject,
                count: snapshot.data?.length,
                onBack: () => Navigator.of(context).pop(_changed),
              ),
            ),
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

                    final results =
                        snapshot.data ?? const <TeacherObservation>[];
                    if (results.isEmpty) {
                      return const _Scrollable(
                        child: Text(
                          'No observations have been shared for this class yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: kLabelGrey),
                        ),
                      );
                    }

                    return ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      itemCount: results.length,
                      itemBuilder: (context, i) => _TimelineEntry(
                        observation: results[i],
                        isLast: i == results.length - 1,
                        onTap: () => _open(results[i]),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.subject,
    required this.count,
    required this.onBack,
  });

  final TeacherSubject subject;

  final int? count;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final total = count;

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: EdgeInsets.fromLTRB(
        4,
        MediaQuery.of(context).padding.top + 6,
        16,
        14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
            color: _ink,
            tooltip: 'Back',
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${subject.gradeLevel} — ${subject.subject}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: kNavy,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    total == null || total == 0
                        ? subject.academicYear
                        : total == 1
                            ? '1 observation'
                            : '$total observations · newest first',
                    style: const TextStyle(fontSize: 12, color: kLabelGrey),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.observation,
    required this.isLast,
    required this.onTap,
  });

  final TeacherObservation observation;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final acknowledged = observation.status == ObservationStatus.acknowledged;
    final accent = acknowledged ? _doneAccent : _pendingAccent;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  height: 22,
                  width: 22,
                  decoration: BoxDecoration(
                    color: acknowledged
                        ? const Color(0xFFE7F7EF)
                        : const Color(0xFFFDF1E3),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    acknowledged ? Icons.check : Icons.schedule,
                    size: 13,
                    color: accent,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 1.5, color: _border),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: _ObservationCard(
                observation: observation,
                accent: accent,
                onTap: onTap,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({
    required this.observation,
    required this.accent,
    required this.onTap,
  });

  final TeacherObservation observation;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strengths = observation.strengthsPreview;
    final actions = observation.actionItemsPreview;
    final comment = observation.latestComment;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.event_outlined, size: 14, color: kLabelGrey),
                const SizedBox(width: 5),
                Text(
                  observation.dateLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const Spacer(),
                Text(
                  observation.status == ObservationStatus.acknowledged
                      ? 'Acknowledged'
                      : 'Pending',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'by ${observation.observerName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: kLabelGrey),
            ),
            if (strengths != null) ...[
              const SizedBox(height: 12),
              const _FieldLabel('Strengths'),
              const SizedBox(height: 4),
              Text(
                strengths,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: _ink,
                ),
              ),
            ],
            if (actions != null) ...[
              const SizedBox(height: 10),
              _IconLine(
                icon: Icons.assignment_outlined,
                accent: _actionAccent,
                text: actions,
              ),
            ],
            if (comment != null) ...[
              const SizedBox(height: 10),
              _CommentPreview(comment: comment),
            ],
          ],
        ),
      ),
    );
  }
}

/// The small caps caption above a previewed field.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 10,
        letterSpacing: 0.9,
        fontWeight: FontWeight.w700,
        color: kLabelGrey,
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({
    required this.icon,
    required this.accent,
    required this.text,
  });

  final IconData icon;
  final Color accent;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 13, color: accent),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, height: 1.35, color: accent),
          ),
        ),
      ],
    );
  }
}

/// The newest reply on the chain, tinted by who wrote it — the same green and
/// blue the detail screen gives the full chain.
class _CommentPreview extends StatelessWidget {
  const _CommentPreview({required this.comment});

  final ObservationComment comment;

  @override
  Widget build(BuildContext context) {
    final accent = comment.isTeacher
        ? const Color(0xFF1E7A4F)
        : const Color(0xFF2F5FD0);
    final tint = comment.isTeacher
        ? const Color(0xFFEFF9F4)
        : const Color(0xFFF0F5FF);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.chat_bubble_outline, size: 13, color: accent),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              comment.content,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.35, color: accent),
            ),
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
