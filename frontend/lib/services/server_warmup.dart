import 'dart:async';

import 'package:http/http.dart' as http;

import 'auth_service.dart' show kApiBaseUrl;

/// `/health` is mounted at the server root in `backend/src/app.ts`, while
/// [kApiBaseUrl] points at `.../api` — so strip the suffix rather than
/// hard-coding a second URL that can drift from the first.
Uri get healthCheckUri {
  final origin = kApiBaseUrl.replaceFirst(RegExp(r'/api/?$'), '');
  return Uri.parse('$origin/health');
}

bool _sent = false;

/// Pokes the backend so it is already awake by the time the first real call
/// arrives. On the free Render tier the server sleeps after 15 minutes idle
/// and takes 20-50s to come back, which otherwise lands on whatever the user
/// touches first.
///
/// Fire and forget by design: returns nothing to await, and swallows every
/// outcome. The response is worthless — the point is that the request was
/// made. Safe to call more than once; only the first call goes out.
void warmUpServer() {
  if (_sent) return;
  _sent = true;

  http
      .get(healthCheckUri)
      .timeout(const Duration(seconds: 60))
      .ignore(); // Errors included: a failed ping still woke the dyno.
}
