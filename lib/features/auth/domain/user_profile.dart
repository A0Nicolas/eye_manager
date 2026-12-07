/// Perfil del usuario según el contrato de la API (Dart puro).
library;

/// Sexo, con el valor que espera la API y la etiqueta para la app.
enum Sex {
  femenino('femenino', 'Femenino'),
  masculino('masculino', 'Masculino'),
  otro('otro', 'Otro'),
  prefieroNoDecir('prefiero_no_decir', 'Prefiero no decir');

  const Sex(this.apiValue, this.label);

  /// Valor en el JSON (`snake_case`).
  final String apiValue;
  final String label;

  static Sex fromApi(String value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => throw FormatException('Sexo desconocido: $value'),
  );
}

/// Objeto `User` del contrato.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.age,
    required this.sex,
    required this.career,
    this.role = 'user',
    this.termsVersion,
    this.termsAcceptedAt,
    this.createdAt,
  });

  final String id;
  final String email;
  final String fullName;
  final int age;
  final Sex sex;
  final String career;

  /// `user` o `admin`.
  final String role;
  final String? termsVersion;
  final DateTime? termsAcceptedAt;
  final DateTime? createdAt;

  /// Primer nombre, para el saludo.
  String get firstName {
    final first = fullName.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? fullName : first;
  }

  factory UserProfile.fromJson(Map<String, Object?> j) => UserProfile(
    id: j['id']! as String,
    email: j['email']! as String,
    fullName: j['full_name']! as String,
    age: (j['age']! as num).toInt(),
    sex: Sex.fromApi(j['sex']! as String),
    career: j['career']! as String,
    role: j['role'] as String? ?? 'user',
    termsVersion: j['terms_version'] as String?,
    termsAcceptedAt: _date(j['terms_accepted_at']),
    createdAt: _date(j['created_at']),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'email': email,
    'full_name': fullName,
    'age': age,
    'sex': sex.apiValue,
    'career': career,
    'role': role,
    'terms_version': termsVersion,
    'terms_accepted_at': termsAcceptedAt?.toUtc().toIso8601String(),
    'created_at': createdAt?.toUtc().toIso8601String(),
  };
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Datos del registro: formulario (paso 1) y términos (paso 2).
class RegistrationData {
  const RegistrationData({
    required this.email,
    required this.password,
    required this.fullName,
    required this.age,
    required this.sex,
    required this.career,
    this.termsAccepted = false,
    this.termsVersion = '',
  });

  final String email;
  final String password;
  final String fullName;
  final int age;
  final Sex sex;
  final String career;

  /// Consentimiento explícito: la casilla marcada por el usuario. Nunca es
  /// verdadero por defecto.
  final bool termsAccepted;

  /// Versión de los términos que se mostró y aceptó.
  final String termsVersion;

  /// Mismos datos con la decisión del paso 2.
  RegistrationData withTerms({
    required bool accepted,
    required String version,
  }) => RegistrationData(
    email: email,
    password: password,
    fullName: fullName,
    age: age,
    sex: sex,
    career: career,
    termsAccepted: accepted,
    termsVersion: version,
  );

  /// Cuerpo de `POST /auth/register`. El correo va recortado y en minúsculas.
  Map<String, Object?> toJson() => {
    'email': normalizeEmail(email),
    'password': password,
    'full_name': fullName.trim(),
    'age': age,
    'sex': sex.apiValue,
    'career': career.trim(),
    'terms_version': termsVersion,
    'terms_accepted': termsAccepted,
  };
}

/// El servidor guarda el correo en minúsculas.
String normalizeEmail(String email) => email.trim().toLowerCase();
