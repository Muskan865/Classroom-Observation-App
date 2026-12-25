import 'dart:async';

import 'package:http/http.dart' as http;

import 'auth_service.dart' show kApiBaseUrl;
import 'network_retry.dart';

/// `/health` is mounted at the server root in `backend/src/app.ts`, while
/// [kApiBaseUrl] points at `.../api` — so strip the suffix rather than
/// hard-coding a second URL that can drift from the first.
Uri get healthCheckUri {
  final origin = kApiBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');
  return Uri.parse('$origin/health');
}

/// The free Render tier sleeps after 15 minutes without traffic. A minute
/// short of that, so a request sent right at the boundary is still treated
/// as possibly asleep.
const Duration kServerIdleSleep = Duration(minutes: 14);

DateTime? _lastAnswerAt;
Future<void>? _waking;

/// Records that the server just answered — any HTTP response at all, error
/// statuses included, since an error still came from a running server.
void markServerAwake() => _lastAnswerAt = DateTime.now();

/// True when nothing has answered yet this session, or not for long enough
/// that the server has probably gone back to sleep.
bool get serverMayBeAsleep {
  final last = _lastAnswerAt;
  return last == null || DateTime.now().difference(last) >= kServerIdleSleep;
}

/// Resolves once the server is answering, so a request that must not be
/// sent twice can go out once, to a server that is awake.
///
/// Writes cannot simply be retried: when a request times out during a wake,
/// Render may still deliver it once the instance is up, and a retry would
/// post the same comment twice. Waking the server with `/health` first —
/// which has no side effects and is safe to repeat — avoids that.
///
/// Returns at once when the server answered recently. Concurrent callers
/// share one wake-up. Never throws: if the server stays unreachable, the
/// real request that follows reports the error itself.
Future<void> ensureServerAwake() {
  if (!serverMayBeAsleep) return Future<void>.value();
  return _waking ??= _wake().whenComplete(() => _waking = null);
}

Future<void> _wake() async {
  try {
    await withAppWideWakeRetry(() async {
      final res = await http.get(healthCheckUri).timeout(kRequestTimeout);
      if (isServerStartingStatus(res.statusCode)) {
        throw ServerStartingException(res.statusCode);
      }
    });
    markServerAwake();
  } catch (_) {
    // Swallowed by design; see [ensureServerAwake].
  }
}

bool _sent = false;

/// Starts waking the backend at launch, so it is already up by the time the
/// first real call arrives instead of that call taking the 20-50s hit.
///
/// Fire and forget: startup does not wait on it. It shares its wake-up with
/// [ensureServerAwake], so a save made while it is still running waits for
/// the same ping instead of starting a second one. Only the first call does
/// anything.
void warmUpServer() {
  if (_sent) return;
  _sent = true;
  unawaited(ensureServerAwake());
}
