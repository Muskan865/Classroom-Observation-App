import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';
import 'network_retry.dart';
import 'server_warmup.dart';

/// A failed request, carrying a message that is safe to show to the user.
class ApiException implements Exception, ConnectionFailure {
  ApiException(
    this.message, {
    this.statusCode,
    this.isConnectionFailure = false,
  });

  final String message;
  final int? statusCode;

  /// True when nothing answered — the transport failed or timed out, rather
  /// than the server replying with an error. [withServerWakeRetry] reads this
  /// to tell a sleeping backend apart from an awake one saying "no".
  @override
  final bool isConnectionFailure;

  @override
  String toString() => message;
}

/// Thin JSON client over the backend's `{ success, data, message }` envelope.
///
/// Attaches the stored bearer token, unwraps `data`, and turns every failure
/// — transport, timeout or API error — into an [ApiException].
///
/// Cold starts on the free Render tier are handled here, so call sites need
/// nothing extra:
///
/// - **Reads** ([get]) are retried while nothing answers, with the
///   "waking up" banner shown. Reading twice has no side effects.
/// - **Writes** are never retried — a request that timed out may still have
///   been delivered. Instead, when the server may have gone to sleep, they
///   first wait for [ensureServerAwake] and are then sent exactly once.
///
/// A caller that reports progress itself (a dashboard's first load) passes
/// `retry: false` and wraps the call in [withServerWakeRetry], so the two
/// retry loops do not multiply.
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  static const _timeout = kRequestTimeout;

  Future<Map<String, dynamic>> get(String path, {bool retry = true}) {
    Future<Map<String, dynamic>> once() => _send(
          () => http.get(
            Uri.parse('$kApiBaseUrl$path'),
            headers: AuthService.instance.authHeaders,
          ),
        );
    return retry ? withAppWideWakeRetry(once) : once();
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) =>
      _write(
        () => http.post(
          Uri.parse('$kApiBaseUrl$path'),
          headers: AuthService.instance.authHeaders,
          body: jsonEncode(body),
        ),
      );

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) =>
      _write(
        () => http.put(
          Uri.parse('$kApiBaseUrl$path'),
          headers: AuthService.instance.authHeaders,
          body: jsonEncode(body),
        ),
      );

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      _write(
        () => http.patch(
          Uri.parse('$kApiBaseUrl$path'),
          headers: AuthService.instance.authHeaders,
          body: jsonEncode(body),
        ),
      );

  Future<Map<String, dynamic>> delete(String path) => _write(
        () => http.delete(
          Uri.parse('$kApiBaseUrl$path'),
          headers: AuthService.instance.authHeaders,
        ),
      );

  /// A write: wake the server if it may be asleep, then send once.
  Future<Map<String, dynamic>> _write(
    Future<http.Response> Function() request,
  ) async {
    await ensureServerAwake();
    return _send(request);
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response res;
    try {
      res = await request().timeout(_timeout);
    } on TimeoutException {
      throw ApiException(
        'The server took too long to respond.',
        isConnectionFailure: true,
      );
    } catch (error) {
      throw ApiException(
        'Cannot reach the server. Check your connection.',
        isConnectionFailure: isConnectionFailure(error),
      );
    }

    // Render's proxy answering for an instance that is still booting. Marked
    // as a connection failure so a read retries it; a write was already
    // gated on the wake-up, so for one this is a plain error.
    if (isServerStartingStatus(res.statusCode)) {
      throw ApiException(
        'The server is starting up. Please try again in a moment.',
        statusCode: res.statusCode,
        isConnectionFailure: true,
      );
    }
    markServerAwake();

    Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Unexpected response from the server.',
        statusCode: res.statusCode,
      );
    }

    final message = body['message'] as String?;

    // The token is gone or no longer valid — drop the session so the app
    // falls back to the login screen instead of retrying forever.
    if (res.statusCode == 401) {
      unawaited(AuthService.instance.logout());
      throw ApiException(
        message ?? 'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }

    if (res.statusCode >= 400 || body['success'] != true) {
      throw ApiException(
        message ?? 'Something went wrong. Please try again.',
        statusCode: res.statusCode,
      );
    }

    return body['data'] as Map<String, dynamic>? ?? const <String, dynamic>{};
  }
}
