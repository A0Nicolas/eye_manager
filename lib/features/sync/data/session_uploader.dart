import '../../auth/data/api_client.dart';
import '../../auth/domain/api_error.dart';

/// Envía una sesión al servidor.
abstract class SessionUploader {
  /// [body] es el de `sessionUploadBody`. Lanza [ApiException] si falla.
  Future<void> upload(Map<String, Object?> body);
}

/// `POST /sessions` con el token de la cuenta abierta.
class HttpSessionUploader implements SessionUploader {
  HttpSessionUploader({required this.api, required this.token});

  final ApiClient api;

  /// Token actual; null = sin sesión.
  final Future<String?> Function() token;

  @override
  Future<void> upload(Map<String, Object?> body) async {
    final t = await token();
    if (t == null) throw const ApiException(ApiErrorCode.unauthorized);
    expectObject(await api.post('/sessions', body, token: t));
  }
}
