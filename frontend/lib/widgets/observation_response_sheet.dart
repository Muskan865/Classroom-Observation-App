import 'package:flutter/material.dart';

import '../models/teacher_dashboard.dart';
import '../services/api_client.dart';
import '../services/teacher_dashboard_service.dart';
import '../theme.dart';

const _ink = Color(0xFF1A1D26);

/// What the sheet produced. Acknowledging returns the refreshed observation;
/// a plain comment returns just the new entry — exactly one is set.
class ObservationResponseResult {
  const ObservationResponseResult.acknowledged(this.detail) : comment = null;
  const ObservationResponseResult.commented(this.comment) : detail = null;

  final TeacherObservationDetail? detail;
  final ObservationComment? comment;
}

/// Opens the response composer. Resolves to null when dismissed.
///
/// With [acknowledging] the response is optional and submitting also marks the
/// observation reviewed; otherwise it is a plain comment and is required.
Future<ObservationResponseResult?> showObservationResponseSheet(
  BuildContext context, {
  required String observationId,
  required bool acknowledging,
}) {
  return showModalBottomSheet<ObservationResponseResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _ResponseSheet(
      observationId: observationId,
      acknowledging: acknowledging,
    ),
  );
}

class _ResponseSheet extends StatefulWidget {
  const _ResponseSheet({
    required this.observationId,
    required this.acknowledging,
  });

  final String observationId;
  final bool acknowledging;

  @override
  State<_ResponseSheet> createState() => _ResponseSheetState();
}

class _ResponseSheetState extends State<_ResponseSheet> {
  final _controller = TextEditingController();

  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _controller.text.trim();

    // A comment is the whole point of its own sheet; a response alongside an
    // acknowledgement is optional.
    if (text.isEmpty && !widget.acknowledging) {
      setState(() => _error = 'Write something first.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final service = TeacherDashboardService.instance;
      final result = widget.acknowledging
          ? ObservationResponseResult.acknowledged(
              await service.acknowledge(widget.observationId, response: text),
            )
          : ObservationResponseResult.commented(
              await service.comment(widget.observationId, text),
            );

      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Could not send that. Please try again.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final acknowledging = widget.acknowledging;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  acknowledging ? 'Acknowledge & Respond' : 'Add a comment',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: kLabelGrey),
                onPressed:
                    _submitting ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            acknowledging
                ? 'Confirms you have read the observation. A response is '
                    'optional and is added to the chain.'
                : 'Your comment is added to the chain and the observer is '
                    'notified.',
            style: const TextStyle(fontSize: 13, color: kLabelGrey),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            enabled: !_submitting,
            autofocus: true,
            maxLines: 5,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: acknowledging
                  ? 'Your response (optional)'
                  : 'Your comment',
              alignLabelWithHint: true,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: const TextStyle(fontSize: 13, color: Color(0xFFC0392B)),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(acknowledging ? 'Acknowledge' : 'Post comment'),
          ),
        ],
      ),
    );
  }
}
