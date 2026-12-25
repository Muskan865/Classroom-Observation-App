import 'package:flutter/material.dart';

import '../models/observation_detail.dart';
import '../models/observation_summary.dart';
import '../services/observation_service.dart';
import '../theme.dart';
import '../widgets/observer_status_label.dart';
import 'observation_form_screen.dart' show ObservationContextCard;

const _ink = Color(0xFF1A1D26);
const _border = Color(0xFFE8EAF1);
const _danger = Color(0xFFC0392B);

/// A submitted or acknowledged observation, read-only.
///
/// Separate from the form rather than a mode of it: once submitted there is
/// nothing to edit, so there are no controllers, no unsaved-changes guard and
/// no save path — just the write-up as text and whatever the teacher said
/// back. The decision of which screen to open lives in `observation_route.dart`.
class ObserverObservationDetailScreen extends StatefulWidget {
  const ObserverObservationDetailScreen({
    super.key,
    required this.observationId,
  });

  /// `observations.id`.
  final String observationId;

  @override
  State<ObserverObservationDetailScreen> createState() =>
      _ObserverObservationDetailScreenState();
}

class _ObserverObservationDetailScreenState
    extends State<ObserverObservationDetailScreen> {
  late Future<ObservationDetail> _future = _load();

  bool _busy = false;

  Future<ObservationDetail> _load() =>
      ObservationService.instance.detail(widget.observationId);

  Future<void> _refresh() {
    final future = _load();
    setState(() {
      _future = future;
    });
    return future.then<void>((_) {}, onError: (Object _) {});
  }

  /// Deleting is permanent, and only offered up until the teacher has
  /// acknowledged — see the guard on the action itself.
  Future<void> _delete(ObservationDetail detail) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this observation?'),
        content: Text(
          // Only a submitted one reaches here alongside a teacher who can see
          // it, so that case says who loses sight of it.
          detail.status == ObservationStatus.submitted
              ? 'This will delete the observation, and ${detail.teacherName} '
                  'will no longer see it. You can’t undo this.'
              : 'This will delete the observation. You can’t undo this.',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: _danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await ObservationService.instance.delete(widget.observationId);
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            detail.taskId == null
                ? 'Observation deleted'
                : 'Observation deleted — the assignment is open again',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        title: const Text(
          'Observation',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          FutureBuilder<ObservationDetail>(
            future: _future,
            builder: (context, snapshot) {
              final detail = snapshot.data;
              if (detail == null) return const SizedBox.shrink();

              // Reading is campus-wide, deleting is not: a colleague's
              // write-up is never the caller's to withdraw. And once the
              // teacher has acknowledged it, it is a shared record even for
              // its author. The backend refuses both, so neither is offered.
              if (!detail.isOwn ||
                  detail.status == ObservationStatus.acknowledged) {
                return const SizedBox.shrink();
              }

              return IconButton(
                tooltip: 'Delete observation',
                icon: _busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_outline, color: _danger),
                onPressed: _busy ? null : () => _delete(detail),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: kNavy,
        onRefresh: _refresh,
        child: FutureBuilder<ObservationDetail>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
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
              );
            }

            final detail = snapshot.data!;

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              children: [
                ObservationContextCard(
                  teacherName: detail.teacherName,
                  classLabel: detail.classLabel,
                  dueDate: detail.dueDate,
                  status: detail.status,
                  observedLabel: detail.observationDateLabel,
                ),
                const SizedBox(height: 12),
                _StatusBanner(detail: detail),
                const SizedBox(height: 12),
                _AuthorLine(detail: detail),
                const SizedBox(height: 6),
                _OriginLine(detail: detail),
                const SizedBox(height: 20),

                // A section the observer left empty is omitted rather than
                // shown as an empty card.
                if (!detail.hasWriteUp)
                  const _EmptyNote(
                    'This observation was submitted without a written report.',
                  )
                else ...[
                  _Section(title: 'STRENGTHS', body: detail.strengths),
                  _Section(
                    title: 'AREAS FOR IMPROVEMENT',
                    body: detail.areasForImprovement,
                  ),
                  _Section(title: 'ACTION ITEMS', body: detail.actionItems),
                  _Section(
                    title: 'OVERALL SUMMARY',
                    body: detail.overallSummary,
                  ),
                ],

                if (detail.comments.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'RESPONSES (${detail.comments.length})',
                    style: const TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w800,
                      color: kLabelGrey,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final comment in detail.comments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CommentCard(comment: comment),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.detail});

  final ObservationDetail detail;

  /// "Jun 18, 2026" from an ISO timestamp, or null when there is none.
  String? _dateOf(String? timestamp) {
    if (timestamp == null) return null;
    final parsed = DateTime.tryParse(timestamp);
    if (parsed == null) return null;
    return formatObservationDate(parsed.toLocal().toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    final acknowledged = _dateOf(detail.acknowledgedAt);
    final submitted = _dateOf(detail.submittedAt);

    // The acknowledgement is the later, more meaningful event when both exist.
    final line = acknowledged != null
        ? 'Acknowledged by ${detail.teacherName} on $acknowledged'
        : submitted != null
            ? 'Submitted on $submitted — waiting for the teacher to review'
            : detail.status.observerLockNote;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: detail.status.tint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            detail.status == ObservationStatus.acknowledged
                ? Icons.check_circle_outline
                : Icons.schedule,
            size: 18,
            color: detail.status.accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              line,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: detail.status.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Who wrote it.
///
/// A class is observed by whoever is free, so the history spans the campus and
/// an entry may well be a colleague's. Saying so is what stops a read-only
/// screen reading as "yours, but locked".
class _AuthorLine extends StatelessWidget {
  const _AuthorLine({required this.detail});

  final ObservationDetail detail;

  @override
  Widget build(BuildContext context) {
    final name = detail.observerName.isEmpty
        ? 'another observer'
        : detail.observerName;

    return Row(
      children: [
        Icon(
          detail.isOwn ? Icons.person_outline : Icons.group_outlined,
          size: 14,
          color: detail.isOwn ? kLabelGrey : kNavy,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            detail.isOwn
                ? 'Written by you'
                : 'Written by $name — read only',
            style: TextStyle(
              fontSize: 12,
              fontWeight: detail.isOwn ? FontWeight.w500 : FontWeight.w700,
              color: detail.isOwn ? kLabelGrey : kNavy,
            ),
          ),
        ),
      ],
    );
  }
}

/// Where the observation came from — an assignment, or the observer's own
/// initiative. A pre-existing assignment may have no recorded author, in which
/// case it says only that it was assigned rather than inventing a name.
class _OriginLine extends StatelessWidget {
  const _OriginLine({required this.detail});

  final ObservationDetail detail;

  @override
  Widget build(BuildContext context) {
    final assignedBy = detail.assignedByName;

    final text = detail.selfInitiated
        ? 'Self-initiated — no assignment behind this one'
        : assignedBy == null
            ? 'From an assignment'
            : 'Assigned by $assignedBy';

    return Row(
      children: [
        Icon(
          detail.selfInitiated ? Icons.bolt_outlined : Icons.assignment_outlined,
          size: 14,
          color: kLabelGrey,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12, color: kLabelGrey),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.body});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final text = body?.trim();
    if (text == null || text.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 10.5,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w800,
              color: kLabelGrey,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            // Plain text, not a disabled input — this reads as a document.
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: _ink,
              ),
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
    // The observer's own entries sit on white; the teacher's are tinted, so
    // the two sides of the exchange are distinguishable at a glance.
    final fromTeacher = comment.isTeacher;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fromTeacher ? const Color(0xFFEFF7F2) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: fromTeacher ? const Color(0xFFCDEEDC) : _border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 13,
                color: fromTeacher ? const Color(0xFF1E7A4F) : kLabelGrey,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  // "Teacher Response" / "Observer" / "Coordinator".
                  comment.roleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.4,
                    fontWeight: FontWeight.w800,
                    color: fromTeacher ? const Color(0xFF1E7A4F) : kLabelGrey,
                  ),
                ),
              ),
              Text(
                comment.timeLabel,
                style: const TextStyle(fontSize: 11, color: kLabelGrey),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            comment.authorName,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            comment.content,
            style: const TextStyle(fontSize: 13, height: 1.4, color: _ink),
          ),
        ],
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: kLabelGrey),
      ),
    );
  }
}
