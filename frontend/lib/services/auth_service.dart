import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'network_retry.dart';
import 'server_warmup.dart';

/// Backend base URL. Override per platform with:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api
/// (Android emulators reach the host machine on 10.0.2.2, not localhost.)
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:3000/api',
);

class AppUser {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? branchId;

  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.branchId,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
        branchId: json['branchId'] as String?,
      );
}

class AuthService extends ChangeNotifier {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const _tokenKey = 'auth_token';

  String? _token;
  AppUser? _user;
  bool _loading = true;

  String? get token => _token;
  AppUser? get user => _user;
  bool get isLoading => _loading;
  bool get isLoggedIn => _token != null && _user != null;

  /// Called once at startup. Reads the stored token and asks the backend
  /// whether it is still valid
  ///
  /// The check rides out a cold start, with the app-wide "waking up" banner
  /// over the startup spinner, so a user who opens the app after the free
  /// tier has gone to sleep lands back in their dashboard rather than on the
  /// sign-in screen.
  Future<void> bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(_tokenKey);

      if (_token != null) {
        try {
          final res = await withAppWideWakeRetry(() async {
            final res = await http
                .get(
                  Uri.parse('$kApiBaseUrl/auth/me'),
                  headers: {'Authorization': 'Bearer $_token'},
                )
                .timeout(kRequestTimeout);
            if (isServerStartingStatus(res.statusCode)) {
              throw ServerStartingException(res.statusCode);
            }
            return res;
          });
          markServerAwake();

          if (res.statusCode == 200) {
            final body = jsonDecode(res.body) as Map<String, dynamic>;
            _user =
                AppUser.fromJson(body['data']['user'] as Map<String, dynamic>);
          } else if (res.statusCode == 401 || res.statusCode == 403) {
            // The server rejected the token itself — it is really dead.
            await _clear();
          }
          // Any other answer (a 500, say) says nothing about the token, so it
          // is kept for the next launch; this one shows the sign-in screen.
        } catch (error) {
          // Still nothing after every retry. The token is kept: it was never
          // shown to be invalid, so the next launch can restore the session.
          if (!isConnectionFailure(error)) await _clear();
        }
      }
    } finally {
      // Whatever happened above, the startup spinner must not run forever.
      _loading = false;
      notifyListeners();
    }
  }

  /// [onStatus] fires between retries while the backend is waking, so the
  /// form can say so instead of showing a bare connection error. Bad
  /// credentials are not retried — that is the server answering.
  Future<void> login(
    String email,
    String password, {
    RetryStatusCallback? onStatus,
  }) async {
    final http.Response res;
    try {
      res = await withServerWakeRetry(
        () async {
          final res = await http
              .post(
                Uri.parse('$kApiBaseUrl/auth/login'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'email': email, 'password': password}),
              )
              .timeout(kRequestTimeout);
          if (isServerStartingStatus(res.statusCode)) {
            throw ServerStartingException(res.statusCode);
          }
          return res;
        },
        onStatus: onStatus,
      );
    } on TimeoutException {
      // Reached only once the retries above are spent, so the server really
      // is not answering. Worded as ApiClient words it: this call bypasses
      // ApiClient, and the wake-up wait is no place to show a raw
      // "TimeoutException after 0:00:20.000000: Future not completed".
      throw Exception('The server took too long to respond.');
    } catch (error) {
      if (isConnectionFailure(error)) {
        throw Exception('Cannot reach the server. Check your connection.');
      }
      rethrow;
    }

    // A sleeping dyno can answer with an HTML error page rather than JSON,
    // which would otherwise surface as a raw FormatException.
    final Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception('Unexpected response from the server.');
    }
    markServerAwake();
    if (res.statusCode != 200 || body['success'] != true) {
      throw Exception(body['message'] ?? 'Login failed');
    }

    _token = body['data']['token'] as String;
    _user = AppUser.fromJson(body['data']['user'] as Map<String, dynamic>);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, _token!);

    notifyListeners();
  }

  /// Re-reads the signed-in user so a profile edit is reflected everywhere
  /// the name or role is shown. Failures are ignored — the cached user stays.
  Future<void> refresh() async {
    if (_token == null) return;

    try {
      // Bounded, so the profile sheet awaiting this cannot hang on a socket
      // that never answers.
      final res = await http.get(
        Uri.parse('$kApiBaseUrl/auth/me'),
        headers: {'Authorization': 'Bearer $_token'},
      ).timeout(kRequestTimeout);
      markServerAwake();
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        _user = AppUser.fromJson(body['data']['user'] as Map<String, dynamic>);
        notifyListeners();
      }
    } catch (_) {
      // Keep whatever we already had.
    }
  }

  Future<void> logout() async {
  
    if (_token != null) {
      http.post(
        Uri.parse('$kApiBaseUrl/auth/logout'),
        headers: {'Authorization': 'Bearer $_token'},
      ).ignore();
    }
    await _clear();
    notifyListeners();
  }

  Map<String, String> get authHeaders => {
        'Content-Type': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  Future<void> _clear() async {
    _token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }
}
