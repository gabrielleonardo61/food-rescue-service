import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Pesan selama server tidak bisa dihubungi; layar memuat ulang sendiri begitu
/// tersambung lagi.
const pesanTerputus = 'Mencoba menghubungkan ke server...';

/// Kesalahan dari backend atau jaringan, dengan pesan yang bisa ditampilkan.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.terputus = false});

  final String message;
  final int? statusCode;

  /// Server tidak membalas sama sekali (jaringan putus atau terlalu lama).
  final bool terputus;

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

  /// True selama server tidak bisa dihubungi; selama itu server dicek tiap 3 detik.
  /// Layar mendengarkannya untuk memuat ulang datanya begitu tersambung lagi.
  final terputus = ValueNotifier<bool>(false);
  Timer? _cek;

  /// Selesai begitu server bisa dihubungi lagi.
  Future<void> tungguTersambung() {
    final tersambung = Completer<void>();
    void dengar() {
      if (terputus.value || tersambung.isCompleted) return;
      terputus.removeListener(dengar);
      tersambung.complete();
    }

    terputus.addListener(dengar);
    dengar();
    return tersambung.future;
  }

  ApiException _putus() {
    terputus.value = true;
    _cek ??= Timer(const Duration(seconds: 3), () {
      _cek = null;
      get('/').ignore(); // berhasil: tersambung; gagal: dicek lagi 3 detik kemudian
    });
    return const ApiException(pesanTerputus, terputus: true);
  }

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
      throw _putus();
    } on http.ClientException {
      throw _putus();
    }
    // Balasan apa pun, termasuk error, berarti server bisa dihubungi.
    terputus.value = false;
    _cek?.cancel();
    _cek = null;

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
