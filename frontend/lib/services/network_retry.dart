import 'dart:async';
import 'dart:math' as math;

/// Retry policy for the free Render tier, where the backend sleeps after 15
/// minutes idle and the first request in has to wake it. For 20-50s the
/// connection is refused, reset, or simply never answered.
///
/// Only connection-level failures are retried. A 401 or a 500 is a real
/// answer from a server that is already awake — retrying it only makes the
/// user wait longer for the same result.

/// Per-attempt ceiling. Without it a socket that hangs during the wake-up
/// never throws, so the retry below would never get its turn.
const Duration kRequestTimeout = Duration(seconds: 20);

/// Total tries, first attempt included — one more than [kRetryBackoff] has
/// gaps, so every wait below is used.
const int kMaxAttempts = 6;

/// Waits between attempts, in order: 2 + 4 + 8 + 15 + 20 = 49s of backoff,
/// matched to a typical free-tier wake. The real window is longer still,
/// since a failed attempt can burn its own [kRequestTimeout] first.
const List<Duration> kRetryBackoff = <Duration>[
  Duration(seconds: 2),
  Duration(seconds: 4),
  Duration(seconds: 8),
  Duration(seconds: 15),
  Duration(seconds: 20),
];

/// Implemented by exceptions that wrap a transport failure and want to stay
/// retryable after the wrapping — see `ApiException`.
abstract class ConnectionFailure {
  bool get isConnectionFailure;
}

/// Progress report from [withServerWakeRetry], for callers that want to say
/// something on screen. The wrapper reports; the screen decides what to draw.
class RetryStatus {
  const RetryStatus({
    required this.attempt,
    required this.maxAttempts,
    required this.nextDelay,
    required this.error,
  });

  /// The attempt that just failed, 1-based.
  final int attempt;
  final int maxAttempts;

  /// How long until the next attempt starts.
  final Duration nextDelay;

  /// What the failed attempt threw, if a caller wants to log it.
  final Object error;

  int get attemptsLeft => maxAttempts - attempt;

  /// A reasonable default line to show. Callers are free to ignore it and
  /// build their own from the fields above.
  String get message => 'Waking up server, please wait...';
}

typedef RetryStatusCallback = void Function(RetryStatus status);

/// True for failures that mean "nothing answered" — DNS, refused, reset,
/// aborted, TLS handshake, timeout.
///
/// Matched on runtime type name and message rather than by importing
/// `dart:io`, which does not exist on the web build.
bool isConnectionFailure(Object error) {
  if (error is ConnectionFailure) return error.isConnectionFailure;
  if (error is TimeoutException) return true;

  switch (error.runtimeType.toString()) {
    case 'SocketException':
    case 'ClientException':
    case 'ClientException with SocketException':
    case 'HandshakeException':
    case 'HttpException':
      return true;
  }

  final text = error.toString().toLowerCase();
  return text.contains('connection reset') ||
      text.contains('connection closed') ||
      text.contains('connection refused') ||
      text.contains('connection terminated') ||
      text.contains('connection attempt failed') ||
      text.contains('software caused connection abort') ||
      text.contains('failed host lookup') ||
      text.contains('broken pipe') ||
      text.contains('network is unreachable');
}

/// Runs [action], retrying it while the server looks asleep.
///
/// Usable around any API call, not just login:
///
/// ```dart
/// final data = await withServerWakeRetry(
///   () => ApiClient.instance.get('/dashboard/observer'),
///   onStatus: (s) => setState(() => _status = s.message),
/// );
/// ```
///
/// [onStatus] fires after each failed attempt, just before the wait. It never
/// fires on success, so a caller that showed a message should clear it in its
/// own `finally`.
Future<T> withServerWakeRetry<T>(
  Future<T> Function() action, {
  RetryStatusCallback? onStatus,
  int maxAttempts = kMaxAttempts,
  List<Duration> backoff = kRetryBackoff,
  bool Function(Object error)? retryIf,
}) async {
  final shouldRetry = retryIf ?? isConnectionFailure;

  for (var attempt = 1;; attempt++) {
    try {
      return await action();
    } catch (error) {
      if (attempt >= maxAttempts || !shouldRetry(error)) rethrow;

      final delay = backoff[math.min(attempt - 1, backoff.length - 1)];
      onStatus?.call(RetryStatus(
        attempt: attempt,
        maxAttempts: maxAttempts,
        nextDelay: delay,
        error: error,
      ));
      await Future<void>.delayed(delay);
    }
  }
}
