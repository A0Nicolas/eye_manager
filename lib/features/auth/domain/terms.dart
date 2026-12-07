/// Términos y condiciones de la cuenta (Dart puro).
///
/// Fuente: docs/contexto/07_login_api_privacidad.md y
/// documentacion/api_contrato.md. Si el texto cambia, cambia también
/// [termsVersion]: el servidor rechaza las versiones viejas.
library;

/// Versión vigente; igual a `TERMS_VERSION` del servidor.
const String termsVersion = '2026-12-06';

const String termsTitle = 'Términos y condiciones de uso de Eye Manager';

/// Una sección de los términos: título y párrafos. Los párrafos que empiezan
/// con "- " son viñetas.
class TermsSection {
  const TermsSection(this.title, this.paragraphs);
  final String title;
  final List<String> paragraphs;
}

const List<TermsSection> termsSections = [
  TermsSection('1. Finalidad académica.', [
    'Eye Manager es un prototipo desarrollado con fines exclusivamente '
        'académicos para la asignatura Lectura y Escritura de Textos '
        'Académicos de la carrera de Tecnologías de la Información de la '
        'Universidad de las Fuerzas Armadas ESPE. Los datos se usarán para '
        'elaborar un trabajo académico sobre tamizaje visual en estudiantes '
        'universitarios.',
  ]),
  TermsSection('2. No es un diagnóstico.', [
    'Los resultados son orientativos. La app no reemplaza un examen hecho '
        'por un profesional de la salud visual. Si notas molestias o la app '
        'te sugiere revisar tu visión, acude a un optómetra u oftalmólogo.',
  ]),
  TermsSection('3. Datos que se recogen.', [
    '- Tu correo, nombre, edad, sexo y carrera.',
    '- Las respuestas del cuestionario de síntomas.',
    '- Los resultados de las pruebas visuales (agudeza, color, enfoque).',
    '- Las condiciones de la prueba (distancia, luz) y la fecha.',
    'No se guardan fotos ni video de la cámara: la cámara solo mide la '
        'distancia en el teléfono.',
  ]),
  TermsSection('4. Datos de salud.', [
    'Los resultados visuales son datos sensibles según la Ley Orgánica de '
        'Protección de Datos Personales del Ecuador (Arts. 4, 25 y 26). Solo '
        'se tratan con tu consentimiento explícito, que das al marcar la '
        'casilla.',
  ]),
  TermsSection('5. Uso y acceso.', [
    'Solo el equipo del proyecto (Nicolás García y Rashell Pinos, Grupo 5) y '
        'el docente de la asignatura acceden a los datos. Para el informe '
        'académico se usan datos agregados o anonimizados; nunca se publica '
        'tu nombre ni tu correo. Los datos no se venden ni se ceden a '
        'terceros.',
  ]),
  TermsSection('6. Conservación.', [
    'Los datos se conservan hasta el cierre del periodo académico y luego se '
        'eliminan o anonimizan.',
  ]),
  TermsSection('7. Tus derechos.', [
    'Puedes retirar tu consentimiento y borrar tu cuenta con todos tus datos '
        'en cualquier momento desde la app ("Borrar mi cuenta y mis datos"). '
        'Es gratuito y tan sencillo como registrarte (LOPDP, Art. 8). También '
        'puedes pedir acceso, rectificación o eliminación escribiendo al '
        'equipo del proyecto.',
  ]),
  TermsSection('8. Seguridad.', [
    'La contraseña se guarda cifrada (argon2) y la comunicación con el '
        'servidor usa HTTPS.',
  ]),
  TermsSection('9. Participación voluntaria.', [
    'Participar es voluntario y no afecta tus calificaciones.',
  ]),
];

/// Texto de la casilla de aceptación (no premarcada).
const String termsCheckboxLabel =
    'He leído y acepto los términos y condiciones';

/// Texto completo en un solo bloque.
String get termsPlainText => [
  termsTitle,
  for (final s in termsSections) [s.title, ...s.paragraphs].join('\n'),
].join('\n\n');
