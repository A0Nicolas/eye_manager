/// Cuenta del usuario (Dart puro): la interfaz que usa la app.
library;

import 'api_error.dart';
import 'user_profile.dart';

export 'api_error.dart';
export 'user_profile.dart';

abstract class AuthRepository {
  /// Crea la cuenta y deja la sesión abierta. Sin `termsAccepted` lanza
  /// [ApiException] con [ApiErrorCode.termsNotAccepted] sin llamar al
  /// servidor: sin consentimiento no se envía nada.
  Future<UserProfile> register(RegistrationData data);

  /// Abre sesión y guarda el token.
  Future<UserProfile> login(String email, String password);

  /// Perfil del servidor (`GET /me`). Con token vencido lanza
  /// [ApiErrorCode.unauthorized] y cierra la sesión local.
  Future<UserProfile> me();

  /// Borra el token y el perfil guardados en el teléfono.
  Future<void> logout();

  /// `DELETE /me`: borra la cuenta y todas sus sesiones en el servidor, y
  /// luego cierra la sesión local.
  Future<void> deleteAccount();

  /// Token guardado; null = sin sesión.
  Future<String?> currentToken();

  /// Último perfil conocido, guardado en el teléfono; sirve sin conexión.
  Future<UserProfile?> cachedUser();
}

/// Lanza si el registro no lleva consentimiento explícito.
void ensureTermsAccepted(RegistrationData data) {
  if (!data.termsAccepted) {
    throw const ApiException(ApiErrorCode.termsNotAccepted);
  }
}
