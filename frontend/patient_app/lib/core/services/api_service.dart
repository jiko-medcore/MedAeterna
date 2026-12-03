import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http_parser/http_parser.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_service.dart';

final apiServiceProvider = Provider<ApiService>((ref) {
  return ApiService(AuthService.instance);
});

class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException({required this.statusCode, required this.message});

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiService {
  // ── Change this to your backend URL ──────────────────────────────────────
  // Override at build/run time with --dart-define=API_BASE_URL=https://...
  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://medcore-0qgd.onrender.com',
  );
  // ─────────────────────────────────────────────────────────────────────────

  final AuthService _authService;

  ApiService(this._authService);

  Future<Map<String, String>> _headers({bool requiresAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (requiresAuth) {
      final token = await _authService.getToken();
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<dynamic> _decode(http.Response response) async {
    final body = utf8.decode(response.bodyBytes);

    // 401 Unauthorized → clear session so the app can redirect to login
    if (response.statusCode == 401) {
      await _authService.handleUnauthorized();
      throw const ApiException(
        statusCode: 401,
        message: 'Session expired. Please log in again.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(body);
    }

    String message;
    try {
      final json = jsonDecode(body);
      message = json['detail'] ?? json['message'] ?? 'Unknown error';
    } catch (_) {
      message = body.isNotEmpty ? body : 'Request failed';
    }

    throw ApiException(statusCode: response.statusCode, message: message);
  }

  Future<dynamic> get(String path, {bool requiresAuth = true}) async {
    final response = await http
        .get(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(requiresAuth: requiresAuth),
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );
    return _decode(response);
  }

  /// Fetches raw bytes (for example, `GET /patients/{id}/qr` PNG images).
  Future<Uint8List> getBytes(String path, {bool requiresAuth = true}) async {
    final headers = <String, String>{'Accept': 'image/png, */*'};
    if (requiresAuth) {
      final token = await _authService.getToken();
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    final response = await http
        .get(Uri.parse('$_baseUrl$path'), headers: headers)
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );

    if (response.statusCode == 401) {
      await _authService.handleUnauthorized();
      throw const ApiException(
        statusCode: 401,
        message: 'Session expired. Please log in again.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }

    throw ApiException(
      statusCode: response.statusCode,
      message: 'Request failed (${response.statusCode})',
    );
  }

  Future<dynamic> post(
    String path,
    Map<String, dynamic> body, {
    bool requiresAuth = false,
  }) async {
    final response = await http
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(requiresAuth: requiresAuth),
          body: jsonEncode(body),
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );
    return _decode(response);
  }

  Future<dynamic> postForm(
    String path,
    Map<String, String> body, {
    bool requiresAuth = false,
  }) async {
    final headers = await _headers(requiresAuth: requiresAuth);
    headers['Content-Type'] = 'application/x-www-form-urlencoded';

    final response = await http
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: headers,
          body: body,
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );
    return _decode(response);
  }

  Future<dynamic> put(
    String path,
    Map<String, dynamic> body, {
    bool requiresAuth = true,
  }) async {
    final response = await http
        .put(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(requiresAuth: requiresAuth),
          body: jsonEncode(body),
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );
    return _decode(response);
  }

  Future<dynamic> patch(
    String path,
    Map<String, dynamic> body, {
    bool requiresAuth = true,
  }) async {
    final response = await http
        .patch(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(requiresAuth: requiresAuth),
          body: jsonEncode(body),
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () {
            throw const ApiException(
              statusCode: 408,
              message: 'Connection timed out',
            );
          },
        );
    return _decode(response);
  }

  MediaType? _detectImageMediaType(Uint8List bytes, String filePath) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return MediaType('image', 'png');
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return MediaType('image', 'jpeg');
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return MediaType('image', 'webp');
    }

    final lower = filePath.toLowerCase();
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return MediaType('image', 'jpeg');
    }
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return null;
  }

  /// Uploads a [file] as multipart/form-data to [path].
  /// [fieldName] defaults to 'file' which matches the FastAPI `File(...)` param name.
  Future<dynamic> postMultipart(
    String path,
    File file, {
    String fieldName = 'file',
    bool requiresAuth = true,
  }) async {
    final token = requiresAuth ? await _authService.getToken() : null;
    final bytes = await file.readAsBytes();
    final contentType = _detectImageMediaType(bytes, file.path);

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_baseUrl$path'),
    );

    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    final fileName = file.path.split(Platform.pathSeparator).last;
    request.files.add(
      http.MultipartFile.fromBytes(
        fieldName,
        bytes,
        filename: fileName,
        contentType: contentType,
      ),
    );

    final streamed = await request.send().timeout(
      const Duration(seconds: 120),
      onTimeout: () {
        throw const ApiException(
          statusCode: 408,
          message: 'Upload timed out',
        );
      },
    );

    final response = await http.Response.fromStream(streamed);
    return _decode(response);
  }
}
