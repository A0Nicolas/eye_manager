/// Validadores del formulario de cuenta (Dart puro).
///
/// Los límites son las reglas de validación de `POST /auth/register` en
/// documentacion/api_contrato.md. Cada función devuelve null si el valor es
/// válido o el mensaje para el usuario.
library;

const int passwordMinLength = 8;
const int passwordMaxLength = 128;
const int fullNameMinLength = 3;
const int fullNameMaxLength = 120;
const int careerMinLength = 2;
const int careerMaxLength = 120;

/// Edad mínima y máxima aceptadas por la API.
const int minAge = 16;
const int maxAge = 99;

// Comprobación sencilla: algo@algo.dominio, sin espacios. El servidor hace
// la validación completa.
final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Escribe tu correo.';
  if (!_email.hasMatch(v)) return 'Revisa el correo: parece incompleto.';
  return null;
}

String? validatePassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Escribe una contraseña.';
  if (v.length < passwordMinLength) {
    return 'Usa al menos $passwordMinLength caracteres.';
  }
  if (v.length > passwordMaxLength) {
    return 'Usa como máximo $passwordMaxLength caracteres.';
  }
  return null;
}

/// Solo comprueba que no esté vacía: al iniciar sesión no se revelan reglas.
String? validateLoginPassword(String? value) =>
    (value ?? '').isEmpty ? 'Escribe tu contraseña.' : null;

String? validatePasswordConfirmation(String? value, String password) {
  if ((value ?? '').isEmpty) return 'Vuelve a escribir la contraseña.';
  if (value != password) return 'Las contraseñas no coinciden.';
  return null;
}

String? validateFullName(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Escribe tu nombre completo.';
  if (v.length < fullNameMinLength) {
    return 'Usa al menos $fullNameMinLength caracteres.';
  }
  if (v.length > fullNameMaxLength) {
    return 'Usa como máximo $fullNameMaxLength caracteres.';
  }
  return null;
}

/// Edad escrita como texto; solo números enteros.
String? validateAge(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Escribe tu edad.';
  final age = int.tryParse(v);
  if (age == null) return 'Escribe tu edad solo con números.';
  if (age < minAge || age > maxAge) {
    return 'La edad debe estar entre $minAge y $maxAge años.';
  }
  return null;
}

String? validateCareer(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Escribe tu carrera.';
  if (v.length < careerMinLength) {
    return 'Usa al menos $careerMinLength caracteres.';
  }
  if (v.length > careerMaxLength) {
    return 'Usa como máximo $careerMaxLength caracteres.';
  }
  return null;
}
