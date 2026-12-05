import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Kesalahan dari backend atau jaringan, dengan pesan yang bisa ditampilkan.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.readToken,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final Future<String?> Function() readToken;
  final Duration timeout;
  final http.Client _client;

  /// Dipanggil saat server menolak token yang dikirim (sesi habis).
  void Function(String token)? saatSesiHabis;

  Future<Object?> get(String path) => _send('GET', path);

  Future<Object?> post(String path, [Object? body]) => _send('POST', path, body);

  Future<Object?> put(String path, [Object? body]) => _send('PUT', path, body);

  Future<Object?> delete(String path, [Object? body]) =>
      _send('DELETE', path, body);

  Future<Object?> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    request.headers['Accept'] = 'application/json';
    final token = await readToken();
    if (token != null) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      throw const ApiException('Server terlalu lama merespons. Coba lagi.');
    } on http.ClientException {
      throw const ApiException('Tidak bisa terhubung ke server.');
    }

    if (response.statusCode == 401 && token != null) {
      saatSesiHabis?.call(token);
    }

    final data = _decode(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data;
    }
    throw ApiException(
      _errorMessage(data, response.statusCode),
      statusCode: response.statusCode,
    );
  }

  Object? _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        throw const ApiException('Balasan server tidak bisa dibaca.');
      }
      return null;
    }
  }

  String _errorMessage(Object? data, int statusCode) {
    if (data is Map && data['detail'] is String) {
      return data['detail'] as String;
    }
    return 'Permintaan gagal (kode $statusCode).';
  }
}
