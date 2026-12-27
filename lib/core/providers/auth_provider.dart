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
    this.roles = const <String>[],
    this.permissions = const <String>[],
    this.isActive = true,
    this.phone,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final List<String> roles;
  final List<String> permissions;
  final bool isActive;
  final String? phone;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    final rawPermissions = json['permissions'];
    return AuthUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'DRIVER',
      roles: rawRoles is List
          ? List<String>.unmodifiable(rawRoles.map((e) => e.toString()))
          : const <String>[],
      permissions: rawPermissions is List
          ? List<String>.unmodifiable(rawPermissions.map((e) => e.toString()))
          : const <String>[],
      isActive: json['isActive'] is bool ? json['isActive'] as bool : true,
      phone: json['phone']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role,
        'roles': roles,
        'permissions': permissions,
        'isActive': isActive,
        if (phone != null) 'phone': phone,
      };
}

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    ApiClient? apiClient,
    this.onLogoutCleanup,
    this.onSessionExpiredNavigation,
  }) : _apiClient = apiClient ?? ApiClient() {
    _apiClient.attachSessionRefreshedHandler(handleSessionRefreshed);
  }

  static const Duration _logoutTimeout = Duration(seconds: 5);

  final ApiClient _apiClient;
  Future<void> Function()? onLogoutCleanup;
  VoidCallback? onSessionExpiredNavigation;

  bool _isLoggedIn = false;
  bool _isRestoringSession = false;
  bool _isLoggingOut = false;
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
  String? get refreshToken => _apiClient.refreshToken;
  String? get errorMessage => _errorMessage;

  void attachLogoutCleanup(Future<void> Function() cleanup) {
    onLogoutCleanup = cleanup;
  }

  void attachSessionExpiredNavigation(VoidCallback? callback) {
    onSessionExpiredNavigation = callback;
  }

  /// Updates [user] and local cache whenever [ApiClient] silently rotates tokens.
  Future<void> handleSessionRefreshed(Map<String, dynamic> decoded) async {
    if (_disposed) return;
    final rawUser = decoded['user'];
    if (rawUser is Map<String, dynamic>) {
      final parsedUser = AuthUser.fromJson(rawUser);
      _user = parsedUser;
      _isLoggedIn = true;
      _isOfflineSession = false;
      _errorMessage = null;
      await _saveCachedUser(parsedUser);
      _notify();
    }
  }

  /// Idempotent handler for runtime 401 Unauthorized responses on protected endpoints.
  Future<void> handleUnauthorized() {
    if (_isRestoringSession || _isLoggingOut || _disposed) {
      return Future<void>.value();
    }
    if (!_isLoggedIn &&
        _apiClient.accessToken == null &&
        _apiClient.refreshToken == null) {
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
      final stored = await _apiClient.loadStoredTokens();
      if (!stored.hasAnyToken) {
        _isLoggedIn = false;
        _user = null;
        return;
      }

      final cachedUser = await _loadCachedUser();
      _user = cachedUser;

      try {
        if (!stored.hasAccessToken && stored.hasRefreshToken) {
          final refreshed = await _apiClient.refreshSessionTokens();
          if (!refreshed) {
            throw const ApiException(
              message: 'Sesi telah berakhir, silakan masuk kembali.',
              statusCode: 401,
            );
          }
        }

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
          // Offline mode: keep local tokens & cached profile so OBD-II readings still work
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

  Future<void> loginWithGoogle(String firebaseIdToken) async {
    final token = firebaseIdToken.trim();
    if (token.isEmpty) {
      throw const ApiException(message: 'Firebase ID token tidak ditemukan');
    }

    _errorMessage = null;
    try {
      final response = await _apiClient.post(
        '/api/v1/auth/google',
        body: {'idToken': token},
      );
      await _applyAuthResponse(response);
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _notify();
      rethrow;
    }
  }

  Future<void> verifyEmail(String email, String code) async {
    final trimmedEmail = email.trim();
    final trimmedCode = code.trim();
    if (trimmedEmail.isEmpty || trimmedCode.isEmpty) {
      throw const ApiException(message: 'Email dan kode OTP wajib diisi');
    }

    _errorMessage = null;
    try {
      final response = await _apiClient.post(
        '/api/v1/auth/verify-email',
        body: {
          'email': trimmedEmail,
          'code': trimmedCode,
        },
      );
      await _applyAuthResponse(response);
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _notify();
      rethrow;
    }
  }

  Future<void> resendOtp(String email) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) {
      throw const ApiException(message: 'Email wajib diisi');
    }

    _errorMessage = null;
    try {
      await _apiClient.post(
        '/api/v1/auth/resend-otp',
        body: {'email': trimmedEmail},
      );
    } on ApiException catch (e) {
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
      if (response is Map<String, dynamic> && response['accessToken'] != null) {
        await _applyAuthResponse(response);
      }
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
    _isLoggingOut = true;
    try {
      var currentRefreshToken = _apiClient.refreshToken;
      var currentAccessToken = _apiClient.accessToken;
      if (currentRefreshToken == null || currentRefreshToken.isEmpty) {
        final stored = await _apiClient.loadStoredTokens();
        currentRefreshToken = stored.refreshToken;
        currentAccessToken ??= stored.accessToken;
      }

      if (currentRefreshToken != null &&
          currentRefreshToken.isNotEmpty &&
          currentAccessToken != null &&
          currentAccessToken.isNotEmpty) {
        try {
          await _apiClient.post(
            '/api/v1/auth/logout',
            body: {'refreshToken': currentRefreshToken},
            timeout: _logoutTimeout,
            skipAuthRefresh: true,
          );
        } catch (_) {
          // Offline / expired session still cleans up local tokens cleanly
        }
      }
    } finally {
      await _finalizeLocalLogout();
    }
  }

  /// Calls `POST /api/v1/auth/logout-all` (allowing 1x token refresh) and clears local state.
  /// Returns the server's `revokedCount` when reachable, or `null` if offline/failed.
  Future<int?> logoutAllDevices() async {
    _isLoggingOut = true;
    int? revokedCount;
    try {
      if (_apiClient.accessToken == null && _apiClient.refreshToken == null) {
        await _apiClient.loadStoredTokens();
      }
      if ((_apiClient.accessToken?.isNotEmpty ?? false) ||
          (_apiClient.refreshToken?.isNotEmpty ?? false)) {
        try {
          final response = await _apiClient.post(
            '/api/v1/auth/logout-all',
            timeout: _logoutTimeout,
          );
          if (response is Map<String, dynamic> && response['revokedCount'] is num) {
            revokedCount = (response['revokedCount'] as num).toInt();
          }
        } catch (_) {
          // Still clear local session cleanly in finally even if offline
        }
      }
    } finally {
      await _finalizeLocalLogout();
    }
    return revokedCount;
  }

  Future<void> _finalizeLocalLogout() async {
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
    _isLoggingOut = false;
    _notify();
  }

  Future<void> signOut() => logout();

  Future<void> _applyAuthResponse(dynamic decoded) async {
    if (decoded is! Map<String, dynamic>) {
      throw const ApiException(message: 'Respons autentikasi server tidak valid');
    }
    final token = decoded['accessToken']?.toString();
    final refreshToken = decoded['refreshToken']?.toString();
    final rawUser = decoded['user'];
    if (token == null || token.isEmpty || rawUser is! Map<String, dynamic>) {
      throw const ApiException(message: 'Data token atau user tidak ditemukan');
    }

    final parsedUser = AuthUser.fromJson(rawUser);
    await _apiClient.setTokens(
      accessToken: token,
      refreshToken: refreshToken,
      persist: true,
    );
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
    await _apiClient.clearTokens(persist: true);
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
