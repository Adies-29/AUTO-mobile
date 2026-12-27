import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../obd/obd_connection_settings.dart';
import 'token_storage.dart';

class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isConflict => statusCode == 409;

  @override
  String toString() => message;
}

/// Centralized HTTP client managing NestJS base URL resolution, Bearer JWT attachment,
/// secure token persistence, single-flight refresh token rotation, and structured errors.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    TokenStorage? tokenStorage,
    this.baseUrlProvider,
    this.onUnauthorized,
    this.onSessionRefreshed,
    this.timeout = const Duration(seconds: 10),
  })  : _httpClient = httpClient ?? http.Client(),
        _tokenStorage = tokenStorage ?? _defaultTokenStorage();

  static TokenStorage _defaultTokenStorage() {
    if (!kIsWeb && Platform.environment['FLUTTER_TEST'] == 'true') {
      return SharedPrefsTokenStorage();
    }
    return SecureTokenStorage();
  }

  static const String accessTokenPrefsKey = SecureTokenStorage.legacyAccessTokenPrefsKey;
  static const String refreshTokenPrefsKey = SecureTokenStorage.legacyRefreshTokenPrefsKey;
  static const String cachedUserPrefsKey = 'auth_user_json';
  static const String selectedVehiclePrefsKey = 'active_vehicle_id';

  final http.Client _httpClient;
  final TokenStorage _tokenStorage;
  String Function()? baseUrlProvider;
  Future<void> Function()? onUnauthorized;
  Future<void> Function(Map<String, dynamic> decoded)? onSessionRefreshed;
  final Duration timeout;

  String? _accessToken;
  String? _refreshToken;
  Future<bool>? _inFlightRefresh;

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;

  void attachBaseUrlProvider(String Function() provider) {
    baseUrlProvider = provider;
  }

  void attachUnauthorizedHandler(Future<void> Function()? handler) {
    onUnauthorized = handler;
  }

  void attachSessionRefreshedHandler(
    Future<void> Function(Map<String, dynamic> decoded)? handler,
  ) {
    onSessionRefreshed = handler;
  }

  Future<StoredAuthTokens> loadStoredTokens() async {
    try {
      final stored = await _tokenStorage.readTokens();
      _accessToken = _normalize(stored.accessToken);
      _refreshToken = _normalize(stored.refreshToken);
      return StoredAuthTokens(
        accessToken: _accessToken,
        refreshToken: _refreshToken,
      );
    } catch (_) {
      return StoredAuthTokens(
        accessToken: _accessToken,
        refreshToken: _refreshToken,
      );
    }
  }

  Future<String?> loadStoredToken() async {
    final stored = await loadStoredTokens();
    return stored.accessToken;
  }

  Future<void> setTokens({
    String? accessToken,
    String? refreshToken,
    bool persist = true,
  }) async {
    _accessToken = _normalize(accessToken);
    _refreshToken = _normalize(refreshToken);
    if (!persist) return;

    try {
      await _tokenStorage.writeTokens(
        accessToken: _accessToken,
        refreshToken: _refreshToken,
      );
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }

  Future<void> setAccessToken(String? token, {bool persist = true}) async {
    final normalized = _normalize(token);
    _accessToken = normalized;
    if (!persist) return;

    try {
      await _tokenStorage.writeTokens(
        accessToken: _accessToken,
        refreshToken: _refreshToken,
      );
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }

  Future<void> clearTokens({bool persist = true}) async {
    _accessToken = null;
    _refreshToken = null;
    if (!persist) return;

    try {
      await _tokenStorage.clearTokens();
    } catch (_) {
      // Ignore storage persistence errors cleanly during tests
    }
  }

  Future<String> resolveBaseUrl() async {
    final provided = baseUrlProvider?.call().trim();
    if (provided != null && provided.isNotEmpty) {
      return provided.replaceAll(RegExp(r'/+$'), '');
    }
    final settings = await ObdConnectionSettings.load();
    return settings.normalizedBackendUrl;
  }

  Map<String, String> buildHeaders({Map<String, String>? extra}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final token = _accessToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  /// Refreshes the session using a single-flight lock so concurrent 401s
  /// share one `/api/v1/auth/refresh` call and avoid triggering backend reuse detection.
  Future<bool> refreshSessionTokens() {
    final existing = _inFlightRefresh;
    if (existing != null) {
      return existing;
    }

    late final Future<bool> flight;
    flight = _performSingleFlightRefresh().whenComplete(() {
      if (identical(_inFlightRefresh, flight)) {
        _inFlightRefresh = null;
      }
    });
    _inFlightRefresh = flight;
    return flight;
  }

  Future<bool> _performSingleFlightRefresh() async {
    var currentRefreshToken = _normalize(_refreshToken);
    if (currentRefreshToken == null) {
      final stored = await _tokenStorage.readTokens();
      currentRefreshToken = _normalize(stored.refreshToken);
      if (currentRefreshToken != null) {
        _refreshToken = currentRefreshToken;
      }
    }

    if (currentRefreshToken == null) {
      return false;
    }

    final baseUrl = await resolveBaseUrl();
    final uri = Uri.parse('$baseUrl/api/v1/auth/refresh');

    http.Response response;
    try {
      response = await _httpClient
          .post(
            uri,
            headers: const <String, String>{
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refreshToken': currentRefreshToken}),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw ApiException(
        message:
            'Koneksi ke $baseUrl timeout. Pastikan backend aktif dan atur Server URL (HP fisik: IP Wi-Fi komputer; Desktop/Web: http://localhost:3000).',
        isNetworkError: true,
      );
    } on SocketException {
      throw ApiException(
        message:
            'Server $baseUrl tidak terjangkau. Periksa koneksi jaringan atau ubah Server URL.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Gagal menghubungi server backend ($baseUrl).',
        isNetworkError: true,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300 && response.bodyBytes.isNotEmpty) {
      dynamic decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        decoded = null;
      }

      if (decoded is Map<String, dynamic>) {
        final nextAccess = _normalize(decoded['accessToken']?.toString());
        final nextRefresh = _normalize(decoded['refreshToken']?.toString());
        if (nextAccess != null) {
          await setTokens(
            accessToken: nextAccess,
            refreshToken: nextRefresh ?? currentRefreshToken,
            persist: true,
          );
          try {
            await onSessionRefreshed?.call(decoded);
          } catch (_) {
            // Do not fail rotation if downstream user cache listener throws
          }
          return true;
        }
      }

      await clearTokens(persist: true);
      return false;
    }

    await clearTokens(persist: true);
    return false;
  }

  Future<bool> _resolveRefreshFor401(String? usedAccessToken) async {
    final existingFlight = _inFlightRefresh;
    if (existingFlight != null) {
      return existingFlight;
    }

    if (_accessToken != null &&
        _accessToken!.isNotEmpty &&
        _accessToken != usedAccessToken) {
      return true;
    }

    return refreshSessionTokens();
  }

  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParameters,
    Duration? timeout,
    bool skipAuthRefresh = false,
  }) async {
    return _send(
      method: 'GET',
      path: path,
      queryParameters: queryParameters,
      requestTimeout: timeout,
      skipAuthRefresh: skipAuthRefresh,
    );
  }

  Future<dynamic> post(
    String path, {
    Object? body,
    Duration? timeout,
    bool skipAuthRefresh = false,
  }) async {
    return _send(
      method: 'POST',
      path: path,
      body: body,
      requestTimeout: timeout,
      skipAuthRefresh: skipAuthRefresh,
    );
  }

  Future<dynamic> patch(
    String path, {
    Object? body,
    Duration? timeout,
    bool skipAuthRefresh = false,
  }) async {
    return _send(
      method: 'PATCH',
      path: path,
      body: body,
      requestTimeout: timeout,
      skipAuthRefresh: skipAuthRefresh,
    );
  }

  Future<dynamic> delete(
    String path, {
    Duration? timeout,
    bool skipAuthRefresh = false,
  }) async {
    return _send(
      method: 'DELETE',
      path: path,
      requestTimeout: timeout,
      skipAuthRefresh: skipAuthRefresh,
    );
  }

  Future<dynamic> postMultipart(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    String? mimeType,
    Duration timeout = const Duration(seconds: 15),
    bool skipAuthRefresh = false,
  }) {
    return _postMultipartInternal(
      path: path,
      fieldName: fieldName,
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      timeout: timeout,
      allowAuthRetry: true,
      skipAuthRefresh: skipAuthRefresh,
    );
  }

  Future<dynamic> _postMultipartInternal({
    required String path,
    required String fieldName,
    required List<int> bytes,
    required String filename,
    String? mimeType,
    required Duration timeout,
    required bool allowAuthRetry,
    required bool skipAuthRefresh,
  }) async {
    final baseUrl = await resolveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath');
    final usedAccessToken = _accessToken;

    // Rebuild a fresh MultipartRequest on every attempt because StreamedRequest cannot be reused
    final request = http.MultipartRequest('POST', uri);
    request.headers['Accept'] = 'application/json';
    if (usedAccessToken != null && usedAccessToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $usedAccessToken';
    }

    MediaType? contentType;
    if (mimeType != null && mimeType.trim().isNotEmpty) {
      try {
        contentType = MediaType.parse(mimeType.trim());
      } catch (_) {
        contentType = null;
      }
    }

    request.files.add(
      http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: filename,
        contentType: contentType,
      ),
    );

    http.Response response;
    try {
      final streamed = await _httpClient.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw ApiException(
        message:
            'Koneksi ke $baseUrl timeout. Pastikan backend aktif dan atur Server URL (HP fisik: IP Wi-Fi komputer; Desktop/Web: http://localhost:3000).',
        isNetworkError: true,
      );
    } on SocketException {
      throw ApiException(
        message:
            'Server $baseUrl tidak terjangkau. Periksa koneksi jaringan atau ubah Server URL.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Gagal menghubungi server backend ($baseUrl).',
        isNetworkError: true,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.bodyBytes.isEmpty) {
        return null;
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    }

    if (response.statusCode == 401 &&
        !skipAuthRefresh &&
        !_isExcludedAuthPath(normalizedPath)) {
      if (allowAuthRetry) {
        final refreshed = await _resolveRefreshFor401(usedAccessToken);
        if (refreshed) {
          return _postMultipartInternal(
            path: path,
            fieldName: fieldName,
            bytes: bytes,
            filename: filename,
            mimeType: mimeType,
            timeout: timeout,
            allowAuthRetry: false,
            skipAuthRefresh: skipAuthRefresh,
          );
        }
      }

      try {
        await onUnauthorized?.call();
      } catch (_) {
        // Always throw the structured ApiException even if cleanup throws
      }
    }

    throw ApiException(
      message: _extractErrorMessage(response),
      statusCode: response.statusCode,
    );
  }

  Future<dynamic> _send({
    required String method,
    required String path,
    Map<String, String>? queryParameters,
    Object? body,
    Duration? requestTimeout,
    bool allowAuthRetry = true,
    bool skipAuthRefresh = false,
  }) async {
    final effectiveTimeout = requestTimeout ?? timeout;
    final baseUrl = await resolveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final rawUri = Uri.parse('$baseUrl$normalizedPath');
    final uri = queryParameters != null && queryParameters.isNotEmpty
        ? rawUri.replace(queryParameters: queryParameters)
        : rawUri;
    final usedAccessToken = _accessToken;
    final headers = buildHeaders();

    http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _httpClient.get(uri, headers: headers).timeout(effectiveTimeout);
        case 'POST':
          response = await _httpClient
              .post(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effectiveTimeout);
        case 'PATCH':
          response = await _httpClient
              .patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(effectiveTimeout);
        case 'DELETE':
          response = await _httpClient.delete(uri, headers: headers).timeout(effectiveTimeout);
        default:
          throw UnsupportedError('HTTP method $method tidak didukung');
      }
    } on TimeoutException {
      throw ApiException(
        message:
            'Koneksi ke $baseUrl timeout. Pastikan backend aktif dan atur Server URL (HP fisik: IP Wi-Fi komputer; Desktop/Web: http://localhost:3000).',
        isNetworkError: true,
      );
    } on SocketException {
      throw ApiException(
        message:
            'Server $baseUrl tidak terjangkau. Periksa koneksi jaringan atau ubah Server URL.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Gagal menghubungi server backend ($baseUrl).',
        isNetworkError: true,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.bodyBytes.isEmpty) {
        return null;
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    }

    if (response.statusCode == 401 &&
        !skipAuthRefresh &&
        !_isExcludedAuthPath(normalizedPath)) {
      if (allowAuthRetry) {
        final refreshed = await _resolveRefreshFor401(usedAccessToken);
        if (refreshed) {
          return _send(
            method: method,
            path: path,
            queryParameters: queryParameters,
            body: body,
            requestTimeout: requestTimeout,
            allowAuthRetry: false,
            skipAuthRefresh: skipAuthRefresh,
          );
        }
      }

      try {
        await onUnauthorized?.call();
      } catch (_) {
        // Always throw the structured ApiException even if cleanup throws
      }
    }

    throw ApiException(
      message: _extractErrorMessage(response),
      statusCode: response.statusCode,
    );
  }

  bool _isExcludedAuthPath(String normalizedPath) {
    final pathOnly = normalizedPath.split('?').first;
    return pathOnly == '/api/v1/auth/login' ||
        pathOnly == '/api/v1/auth/google' ||
        pathOnly == '/api/v1/auth/register' ||
        pathOnly == '/api/v1/auth/verify-email' ||
        pathOnly == '/api/v1/auth/resend-otp' ||
        pathOnly == '/api/v1/auth/refresh' ||
        pathOnly.endsWith('/auth/login') ||
        pathOnly.endsWith('/auth/google') ||
        pathOnly.endsWith('/auth/register') ||
        pathOnly.endsWith('/auth/verify-email') ||
        pathOnly.endsWith('/auth/resend-otp') ||
        pathOnly.endsWith('/auth/refresh');
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        final rawMsg = decoded['message'];
        if (rawMsg is String && rawMsg.trim().isNotEmpty) {
          return rawMsg.trim();
        }
        if (rawMsg is List && rawMsg.isNotEmpty) {
          return rawMsg.map((e) => e.toString()).join(', ');
        }
      }
    } catch (_) {
      // Fall back to status-based messages when response body isn't JSON
    }

    switch (response.statusCode) {
      case 401:
        return 'Sesi tidak valid atau kredensial salah (401)';
      case 403:
        return 'Anda tidak memiliki izin akses untuk data ini (403)';
      case 404:
        return 'Data tidak ditemukan di server (404)';
      case 409:
        return 'Data sudah terdaftar / konflik (409)';
      default:
        return 'Permintaan gagal (${response.statusCode})';
    }
  }

  String? _normalize(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void dispose() {
    _httpClient.close();
  }
}
