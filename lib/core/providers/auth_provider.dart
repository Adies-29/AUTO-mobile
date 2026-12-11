import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';

class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String? phone;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'DRIVER',
      phone: json['phone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        if (phone != null) 'phone': phone,
      };
}

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    ApiClient? apiClient,
    this.onLogoutCleanup,
    this.onSessionExpiredNavigation,
  }) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;
  Future<void> Function()? onLogoutCleanup;
  VoidCallback? onSessionExpiredNavigation;

  bool _isLoggedIn = false;
  bool _isRestoringSession = false;
  bool _isOfflineSession = false;
  AuthUser? _user;
  String? _errorMessage;
  Future<void>? _inFlightUnauthorized;
  bool _disposed = false;

  bool get isLoggedIn => _isLoggedIn;
  bool get isRestoringSession => _isRestoringSession;
  bool get isOfflineSession => _isOfflineSession;
  AuthUser? get user => _user;
  String? get email => _user?.email;
  String? get accessToken => _apiClient.accessToken;
  String? get errorMessage => _errorMessage;

  void attachLogoutCleanup(Future<void> Function() cleanup) {
    onLogoutCleanup = cleanup;
  }

  void attachSessionExpiredNavigation(VoidCallback? callback) {
    onSessionExpiredNavigation = callback;
  }

  /// Idempotent handler for runtime 401 Unauthorized responses on protected endpoints.
  Future<void> handleUnauthorized() {
    if (_isRestoringSession || _disposed) {
      return Future<void>.value();
    }
    if (!_isLoggedIn && _apiClient.accessToken == null) {
      return Future<void>.value();
    }
    return _inFlightUnauthorized ??= _performUnauthorizedLogout().whenComplete(() {
      _inFlightUnauthorized = null;
    });
  }

  Future<void> _performUnauthorizedLogout() async {
    try {
      await onLogoutCleanup?.call();
    } catch (_) {
      // Always proceed clearing auth session cleanly
    }
    await _clearPersistedSession();
    _isLoggedIn = false;
    _isOfflineSession = false;
    _user = null;
    _errorMessage = 'Sesi telah berakhir, silakan masuk kembali.';
    _notify();
    onSessionExpiredNavigation?.call();
  }

  Future<void> restoreSession() async {
    _isRestoringSession = true;
    _errorMessage = null;
    _notify();

    try {
      final token = await _apiClient.loadStoredToken();
      if (token == null || token.isEmpty) {
        _isLoggedIn = false;
        _user = null;
        return;
      }

      final cachedUser = await _loadCachedUser();
      _user = cachedUser;

      try {
        final me = await _apiClient.get('/api/v1/auth/me');
        if (me is Map<String, dynamic>) {
          final resolvedUser = AuthUser.fromJson(me);
          _user = resolvedUser;
          await _saveCachedUser(resolvedUser);
        }
        _isLoggedIn = true;
        _isOfflineSession = false;
      } on ApiException catch (e) {
        if (e.isUnauthorized) {
          await _clearPersistedSession();
          _isLoggedIn = false;
          _isOfflineSession = false;
          _user = null;
          _errorMessage = 'Sesi telah berakhir, silakan masuk kembali.';
        } else if (e.isNetworkError) {
          // Offline mode: keep local token & cached profile so OBD-II readings still work
          _isLoggedIn = true;
          _isOfflineSession = true;
          _errorMessage = null;
        } else {
          _isLoggedIn = true;
          _isOfflineSession = false;
        }
      }
    } finally {
      _isRestoringSession = false;
      _notify();
    }
  }

  Future<void> login(String email, String password) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || password.isEmpty) {
      throw const ApiException(message: 'Email dan password wajib diisi');
    }

    _errorMessage = null;
    try {
      final response = await _apiClient.post(
        '/api/v1/auth/login',
        body: {
          'email': trimmedEmail,
          'password': password,
        },
      );
      await _applyAuthResponse(response);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        const msg = 'Email atau password salah';
        _errorMessage = msg;
        _notify();
        throw const ApiException(message: msg, statusCode: 401);
      }
      _errorMessage = e.message;
      _notify();
      rethrow;
    }
  }

  Future<void> register(
    String name,
    String email,
    String password, {
    String? phone,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();
    if (trimmedName.isEmpty || trimmedEmail.isEmpty || password.isEmpty) {
      throw const ApiException(message: 'Nama, email, dan password wajib diisi');
    }

    _errorMessage = null;
    try {
      final response = await _apiClient.post(
        '/api/v1/auth/register',
        body: {
          'name': trimmedName,
          'email': trimmedEmail,
          'password': password,
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        },
      );
      await _applyAuthResponse(response);
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        const msg = 'Email sudah terdaftar. Silakan gunakan email lain atau masuk.';
        _errorMessage = msg;
        _notify();
        throw const ApiException(message: msg, statusCode: 409);
      }
      _errorMessage = e.message;
      _notify();
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      await onLogoutCleanup?.call();
    } catch (_) {
      // Always proceed clearing auth session cleanly
    }
    await _clearPersistedSession();
    _isLoggedIn = false;
    _isOfflineSession = false;
    _user = null;
    _errorMessage = null;
    _notify();
  }

  Future<void> signOut() => logout();

  Future<void> _applyAuthResponse(dynamic decoded) async {
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException(message: 'Respons autentikasi server tidak valid');
    }
    final token = decoded['accessToken']?.toString();
    final rawUser = decoded['user'];
    if (token == null || token.isEmpty || rawUser is! Map<String, dynamic>) {
      throw const ApiException(message: 'Data token atau user tidak ditemukan');
    }

    final parsedUser = AuthUser.fromJson(rawUser);
    await _apiClient.setAccessToken(token, persist: true);
    await _saveCachedUser(parsedUser);
    _user = parsedUser;
    _isLoggedIn = true;
    _isOfflineSession = false;
    _errorMessage = null;
    _notify();
  }

  Future<AuthUser?> _loadCachedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(ApiClient.cachedUserPrefsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AuthUser.fromJson(decoded);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCachedUser(AuthUser user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(ApiClient.cachedUserPrefsKey, jsonEncode(user.toJson()));
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }

  Future<void> _clearPersistedSession() async {
    await _apiClient.setAccessToken(null, persist: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await Future.wait([
        prefs.remove(ApiClient.cachedUserPrefsKey),
        prefs.remove(ApiClient.selectedVehiclePrefsKey),
      ]);
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
