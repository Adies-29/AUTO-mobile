import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../obd/obd_connection_settings.dart';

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
/// token persistence, and structured error extraction.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    this.baseUrlProvider,
    this.onUnauthorized,
    this.timeout = const Duration(seconds: 10),
  }) : _httpClient = httpClient ?? http.Client();

  static const String accessTokenPrefsKey = 'auth_access_token';
  static const String cachedUserPrefsKey = 'auth_user_json';
  static const String selectedVehiclePrefsKey = 'active_vehicle_id';

  final http.Client _httpClient;
  String Function()? baseUrlProvider;
  Future<void> Function()? onUnauthorized;
  final Duration timeout;

  String? _accessToken;

  String? get accessToken => _accessToken;

  void attachBaseUrlProvider(String Function() provider) {
    baseUrlProvider = provider;
  }

  void attachUnauthorizedHandler(Future<void> Function()? handler) {
    onUnauthorized = handler;
  }

  Future<String?> loadStoredToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(accessTokenPrefsKey);
      _accessToken = (token != null && token.trim().isNotEmpty) ? token.trim() : null;
      return _accessToken;
    } catch (_) {
      return _accessToken;
    }
  }

  Future<void> setAccessToken(String? token, {bool persist = true}) async {
    final normalized = (token != null && token.trim().isNotEmpty) ? token.trim() : null;
    _accessToken = normalized;
    if (!persist) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (normalized == null) {
        await prefs.remove(accessTokenPrefsKey);
      } else {
        await prefs.setString(accessTokenPrefsKey, normalized);
      }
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

  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    return _send(
      method: 'GET',
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<dynamic> post(
    String path, {
    Object? body,
  }) async {
    return _send(
      method: 'POST',
      path: path,
      body: body,
    );
  }

  Future<dynamic> patch(
    String path, {
    Object? body,
  }) async {
    return _send(
      method: 'PATCH',
      path: path,
      body: body,
    );
  }

  Future<dynamic> delete(String path) async {
    return _send(
      method: 'DELETE',
      path: path,
    );
  }

  Future<dynamic> postMultipart(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    String? mimeType,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final baseUrl = await resolveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$normalizedPath');

    final request = http.MultipartRequest('POST', uri);
    request.headers['Accept'] = 'application/json';
    final token = _accessToken;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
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

    if (response.statusCode == 401 && !_isExcludedAuthPath(normalizedPath)) {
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
  }) async {
    final baseUrl = await resolveBaseUrl();
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final rawUri = Uri.parse('$baseUrl$normalizedPath');
    final uri = queryParameters != null && queryParameters.isNotEmpty
        ? rawUri.replace(queryParameters: queryParameters)
        : rawUri;
    final headers = buildHeaders();

    http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _httpClient.get(uri, headers: headers).timeout(timeout);
        case 'POST':
          response = await _httpClient
              .post(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(timeout);
        case 'PATCH':
          response = await _httpClient
              .patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null)
              .timeout(timeout);
        case 'DELETE':
          response = await _httpClient.delete(uri, headers: headers).timeout(timeout);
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

    if (response.statusCode == 401 && !_isExcludedAuthPath(normalizedPath)) {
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
        pathOnly == '/api/v1/auth/register' ||
        pathOnly.endsWith('/auth/login') ||
        pathOnly.endsWith('/auth/register');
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

  void dispose() {
    _httpClient.close();
  }
}
