import 'package:flutter/material.dart';

import '../models/observation_summary.dart';
import '../models/teacher_dashboard.dart';
import '../services/teacher_dashboard_service.dart';
import '../theme.dart';
import '../widgets/observation_response_sheet.dart';

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);

/// The observation write-up and its comment chain.
///
/// Pops `true` when anything changed — a comment or an acknowledgement — so
/// the list or dashboard that opened it knows to refresh.
class ObservationDetailScreen extends StatefulWidget {
  const ObservationDetailScreen({super.key, required this.observationId});

  final String observationId;

  @override
  State<ObservationDetailScreen> createState() =>
      _ObservationDetailScreenState();
}

class _ObservationDetailScreenState extends State<ObservationDetailScreen> {
  late Future<TeacherObservationDetail> _future = _load();

  /// Whether to tell the caller to refresh when this screen closes.
  bool _changed = false;

  Future<TeacherObservationDetail> _load() =>
      TeacherDashboardService.instance.detail(widget.observationId);

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  /// Replaces the loaded observation with one a write already returned, so the
  /// screen re-renders without a second round trip.
  void _apply(TeacherObservationDetail detail) {
    _changed = true;
    setState(() {
      _future = Future.value(detail);
    });
  }

  Future<void> _acknowledge(TeacherObservationDetail detail) async {
    final result = await showObservationResponseSheet(
      context,
      observationId: detail.id,
      acknowledging: true,
    );
    if (result == null || !mounted) return;

    _apply(result.detail!);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Observation acknowledged')),
    );
  }

  Future<void> _addComment(TeacherObservationDetail detail) async {
    final result = await showObservationResponseSheet(
      context,
      observationId: detail.id,
      acknowledging: false,
    );
    if (result == null || !mounted) return;

    // Only the comment comes back from this path, so it is appended to what
    // is already on screen rather than replacing the whole observation.
    _apply(
      TeacherObservationDetail(
        observation: detail.observation,
        teacherName: detail.teacherName,
        campusName: detail.campusName,
        strengths: detail.strengths,
        areasForImprovement: detail.areasForImprovement,
        actionItems: detail.actionItems,
        overallSummary: detail.overallSummary,
        acknowledgedAt: detail.acknowledgedAt,
        comments: [...detail.comments, result.comment!],
      ),
    );
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Comment added')));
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
          backgroundColor: kNavy,
          foregroundColor: Colors.white,
          title: const Text('Observation'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
        ),
        body: FutureBuilder<TeacherObservationDetail>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return _ErrorState(
                message: '${snapshot.error}',
                onRetry: _refresh,
              );
            }

            final detail = snapshot.data;
            if (detail == null) {
              return _ErrorState(
                message: 'That observation is no longer available.',
                onRetry: _refresh,
              );
            }

            return _Body(
              detail: detail,
              onAcknowledge: () => _acknowledge(detail),
              onComment: () => _addComment(detail),
            );
          },
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.detail,
    required this.onAcknowledge,
    required this.onComment,
  });

  final TeacherObservationDetail detail;
  final VoidCallback onAcknowledge;
  final VoidCallback onComment;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            _Header(detail: detail),
            const SizedBox(height: 18),
            _Section(
              icon: Icons.star_outline,
              accent: const Color(0xFFB8860B),
              tint: const Color(0xFFFDF9EC),
              title: 'Strengths',
              body: detail.strengths,
            ),
            _Section(
              icon: Icons.trending_up,
              accent: const Color(0xFF2F5FD0),
              tint: const Color(0xFFF0F5FF),
              title: 'Areas for Improvement',
              body: detail.areasForImprovement,
            ),
            _Section(
              icon: Icons.assignment_outlined,
              accent: const Color(0xFF6B4FD0),
              tint: const Color(0xFFF5F1FF),
              title: 'Action Items',
              body: detail.actionItems,
            ),
            _Section(
              icon: Icons.description_outlined,
              accent: const Color(0xFF3A7A6B),
              tint: const Color(0xFFEFF7F4),
              title: 'Overall Summary',
              body: detail.overallSummary,
            ),
            for (final comment in detail.comments)
              _CommentCard(comment: comment),
            if (!detail.isAcknowledged) ...[
              const SizedBox(height: 8),
              FilledButton(
                onPressed: onAcknowledge,
                child: const Text('Acknowledge & Respond'),
              ),
            ],
          ],
        ),
        // Always available, so the chain stays open after acknowledging.
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            onPressed: onComment,
            backgroundColor: kNavy,
            foregroundColor: Colors.white,
            tooltip: 'Add a comment',
            child: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.detail});

  final TeacherObservationDetail detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                detail.teacherName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _StatusBadge(status: detail.status),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          detail.classLabel,
          style: const TextStyle(fontSize: 13, color: kLabelGrey),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            _Meta(
              icon: Icons.event_outlined,
              text: detail.observation.dateLabel,
            ),
            _Meta(icon: Icons.person_outline, text: detail.observation.observerName),
            _Meta(icon: Icons.place_outlined, text: detail.campusName),
          ],
        ),
      ],
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: kLabelGrey),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, color: kLabelGrey)),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ObservationStatus status;

  /// The teacher's wording: a submitted observation is one they still owe a
  /// response, which "Submitted" does not convey from their side — and which
  /// "Pending Review" muddles, since the review being waited on is theirs.
  String get _label => status == ObservationStatus.submitted
      ? 'Awaiting your response'
      : status.label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: status.tint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: status.accent,
        ),
      ),
    );
  }
}

/// One titled block of the write-up. Renders nothing when the observer left
/// the field empty, rather than an empty card.
class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.accent,
    required this.tint,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color accent;
  final Color tint;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final text = body?.trim();
    if (text == null || text.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tint,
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
                Icon(icon, size: 16, color: accent),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(11)),
            ),
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.45, color: _ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentCard extends StatelessWidget {
  const _CommentCard({required this.comment});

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
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: tint,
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
                Icon(Icons.chat_bubble_outline, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    comment.roleLabel,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                Text(
                  comment.timeLabel,
                  style: const TextStyle(fontSize: 11, color: kLabelGrey),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(11)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  comment.content,
                  style:
                      const TextStyle(fontSize: 13, height: 1.45, color: _ink),
                ),
                const SizedBox(height: 8),
                Text(
                  comment.authorName,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kLabelGrey,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
        ),
      ),
    );
  }
}
