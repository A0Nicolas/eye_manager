/// Errores de la API con mensajes para el usuario (Dart puro).
///
/// Códigos de `detail` según documentacion/api_contrato.md, más los errores
/// propios del cliente (red, tiempo de espera, respuesta inesperada).
library;

enum ApiErrorCode {
  emailTaken(
    'email_taken',
    'Ese correo ya tiene una cuenta. Inicia sesión o usa otro correo.',
  ),
  invalidCredentials(
    'invalid_credentials',
    'El correo o la contraseña no son correctos.',
  ),
  termsNotAccepted(
    'terms_not_accepted',
    'Para crear la cuenta tienes que aceptar los términos y condiciones.',
  ),
  validationError(
    'validation_error',
    'Algún dato no cumple las reglas. Revísalos e inténtalo de nuevo.',
  ),
  unauthorized(
    'unauthorized',
    'Tu sesión ya no es válida. Vuelve a iniciar sesión.',
  ),
  forbidden('forbidden', 'No tienes permiso para hacer esto.'),
  notFound('not_found', 'No se encontró lo que buscabas.'),

  /// Bloqueo temporal tras varios intentos fallidos de inicio de sesión.
  tooManyAttempts(
    'too_many_attempts',
    'Hiciste demasiados intentos fallidos. Espera 15 minutos e inténtalo de '
        'nuevo.',
  ),

  /// Sin conexión o el servidor no responde.
  network(
    'network',
    'No hay conexión con el servidor. Revisa tu internet e inténtalo de '
        'nuevo.',
  ),
  timeout(
    'timeout',
    'El servidor tardó demasiado en responder. Inténtalo de nuevo en un '
        'momento.',
  ),

  /// Error del servidor o respuesta que no sigue el contrato.
  server(
    'server',
    'Algo falló en el servidor. Inténtalo de nuevo en un momento.',
  );

  const ApiErrorCode(this.detail, this.defaultMessage);

  /// Valor de `detail` en la respuesta de error.
  final String detail;
  final String defaultMessage;

  static ApiErrorCode? fromDetail(String? detail) {
    for (final c in values) {
      if (c.detail == detail) return c;
    }
    return null;
  }
}

/// Error de una llamada a la API.
class ApiException implements Exception {
  const ApiException(this.code, {this.customMessage, this.status});

  final ApiErrorCode code;

  /// Texto que reemplaza al mensaje por defecto del código.
  final String? customMessage;

  /// Código HTTP, si hubo respuesta.
  final int? status;

  /// Texto para el usuario, en español.
  String get message => customMessage ?? code.defaultMessage;

  /// Hay que volver a iniciar sesión.
  bool get needsLogin => code == ApiErrorCode.unauthorized;

  /// Falla transitoria: tiene sentido reintentar más tarde.
  bool get isTransient => switch (code) {
    ApiErrorCode.network || ApiErrorCode.timeout || ApiErrorCode.server => true,
    _ => false,
  };

  /// Códigos cuyo texto del servidor es más preciso que el de la app:
  /// `validation_error` dice qué campo falla y `terms_not_accepted` también
  /// llega con una versión de términos vieja, con un mensaje que pide
  /// actualizar la app (decisiones del servidor del 07/12/2026).
  static const _serverWording = {
    ApiErrorCode.validationError,
    ApiErrorCode.termsNotAccepted,
  };

  /// Convierte una respuesta de error `{"detail", "message"}`. Para los
  /// demás códigos conocidos usa el texto propio de la app (tuteo, español
  /// neutro). Los códigos extra del servidor (`method_not_allowed`, `error`)
  /// y los desconocidos se tratan según el código HTTP.
  factory ApiException.fromResponse(int status, Object? body) {
    String? detail;
    String? serverMessage;
    if (body is Map) {
      final d = body['detail'];
      if (d is String) detail = d;
      final m = body['message'];
      if (m is String && m.trim().isNotEmpty) serverMessage = m.trim();
    }
    final code =
        ApiErrorCode.fromDetail(detail) ??
        switch (status) {
          401 => ApiErrorCode.unauthorized,
          403 => ApiErrorCode.forbidden,
          404 => ApiErrorCode.notFound,
          429 => ApiErrorCode.tooManyAttempts,
          422 => ApiErrorCode.validationError,
          _ => ApiErrorCode.server,
        };
    return ApiException(
      code,
      status: status,
      customMessage: _serverWording.contains(code) ? serverMessage : null,
    );
  }

  @override
  String toString() => 'ApiException(${code.detail}, $status): $message';
}
