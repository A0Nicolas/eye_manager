import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/api_error.dart';

/// Llamadas JSON a la API con tiempo de espera y errores tipados.
///
/// Toda falla sale como [ApiException]: errores del contrato
/// (`{"detail", "message"}`), sin conexión, tiempo agotado o respuesta
/// inesperada.
class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : baseUrl = _trimSlash(baseUrl),
       _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final Duration timeout;

  static String _trimSlash(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  Future<Object?> get(String path, {String? token}) =>
      _send('GET', path, token: token);

  Future<Object?> post(String path, Object? body, {String? token}) =>
      _send('POST', path, body: body, token: token);

  Future<Object?> delete(String path, {String? token}) =>
      _send('DELETE', path, token: token);

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    String? token,
  }) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(ApiErrorCode.timeout);
    } on Exception {
      // ClientException, SocketException, HandshakeException…
      throw const ApiException(ApiErrorCode.network);
    }
    final decoded = _decode(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    throw ApiException.fromResponse(response.statusCode, decoded);
  }

  static Object? _decode(http.Response r) {
    if (r.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  void close() => _client.close();
}

/// El cuerpo debía ser un objeto JSON; si no, la respuesta no sigue el
/// contrato.
Map<String, Object?> expectObject(Object? body) {
  if (body is Map) return body.cast<String, Object?>();
  throw const ApiException(ApiErrorCode.server);
}
