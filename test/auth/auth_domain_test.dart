import 'package:eye_manager/features/auth/data/api_config.dart';
import 'package:eye_manager/features/auth/domain/auth_repository.dart';
import 'package:eye_manager/features/auth/domain/terms.dart';
import 'package:eye_manager/features/auth/domain/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('validadores', () {
    test('correo', () {
      for (final (v, ok) in [
        ('ana@espe.edu.ec', true),
        ('  Ana@Espe.edu.ec  ', true),
        ('a.b+c@d.co', true),
        ('', false),
        ('   ', false),
        ('ana', false),
        ('ana@', false),
        ('ana@espe', false),
        ('ana @espe.ec', false),
        ('ana@espe.e', false),
        ('@espe.ec', false),
      ]) {
        expect(validateEmail(v) == null, ok, reason: '"$v"');
      }
      expect(validateEmail(null), isNotNull);
    });

    test('contraseña de 8 a 128', () {
      for (final (n, ok) in [
        (0, false),
        (7, false),
        (8, true),
        (64, true),
        (128, true),
        (129, false),
      ]) {
        expect(validatePassword('a' * n) == null, ok, reason: '$n');
      }
      expect(validateLoginPassword(''), isNotNull);
      expect(validateLoginPassword('x'), isNull);
    });

    test('confirmar contraseña', () {
      expect(validatePasswordConfirmation('minimo8car', 'minimo8car'), isNull);
      expect(
        validatePasswordConfirmation('minimo8ca', 'minimo8car'),
        isNotNull,
      );
      expect(validatePasswordConfirmation('', 'minimo8car'), isNotNull);
      expect(validatePasswordConfirmation(null, 'x'), isNotNull);
    });

    test('nombre de 3 a 120', () {
      for (final (v, ok) in [
        ('', false),
        ('Al', false),
        ('  Al  ', false),
        ('Ana', true),
        ('Ana Pérez', true),
        ('a' * 120, true),
        ('a' * 121, false),
      ]) {
        expect(validateFullName(v) == null, ok, reason: '"$v"');
      }
    });

    test('edad de 16 a 99', () {
      for (final (v, ok) in [
        ('', false),
        ('abc', false),
        ('20.5', false),
        ('15', false),
        ('16', true),
        (' 20 ', true),
        ('99', true),
        ('100', false),
        ('-20', false),
      ]) {
        expect(validateAge(v) == null, ok, reason: '"$v"');
      }
      expect(minAge, 16);
      expect(maxAge, 99);
    });

    test('carrera de 2 a 120', () {
      for (final (v, ok) in [
        ('', false),
        ('T', false),
        ('TI', true),
        ('Tecnologías de la Información', true),
        ('a' * 120, true),
        ('a' * 121, false),
      ]) {
        expect(validateCareer(v) == null, ok, reason: '"$v"');
      }
    });
  });

  group('sexo', () {
    test('valores del contrato y etiquetas', () {
      expect(
        {for (final s in Sex.values) s.apiValue: s.label},
        {
          'femenino': 'Femenino',
          'masculino': 'Masculino',
          'otro': 'Otro',
          'prefiero_no_decir': 'Prefiero no decir',
        },
      );
      for (final s in Sex.values) {
        expect(Sex.fromApi(s.apiValue), s);
      }
      expect(() => Sex.fromApi('x'), throwsFormatException);
    });
  });

  group('perfil', () {
    test('lee y escribe el objeto User del contrato', () {
      final j = {
        'id': 'uuid',
        'email': 'ana@espe.edu.ec',
        'full_name': 'Ana Pérez',
        'age': 20,
        'sex': 'femenino',
        'career': 'Tecnologías de la Información',
        'role': 'user',
        'terms_version': '2026-12-06',
        'terms_accepted_at': '2026-12-06T21:06:21Z',
        'created_at': '2026-12-06T21:06:21Z',
      };
      final u = UserProfile.fromJson(j);
      expect(u.fullName, 'Ana Pérez');
      expect(u.firstName, 'Ana');
      expect(u.sex, Sex.femenino);
      expect(u.termsAcceptedAt, DateTime.utc(2026, 12, 6, 21, 6, 21));
      final back = u.toJson();
      expect(back['full_name'], 'Ana Pérez');
      expect(back['sex'], 'femenino');
      expect(UserProfile.fromJson(back).termsAcceptedAt, u.termsAcceptedAt);
    });

    test('registro en snake_case con correo en minúsculas', () {
      const data = RegistrationData(
        email: ' Ana@ESPE.edu.ec ',
        password: 'minimo8car',
        fullName: ' Ana Pérez ',
        age: 20,
        sex: Sex.prefieroNoDecir,
        career: 'TI',
      );
      expect(data.termsAccepted, isFalse, reason: 'nunca premarcado');
      final j = data.withTerms(accepted: true, version: termsVersion).toJson();
      expect(j, {
        'email': 'ana@espe.edu.ec',
        'password': 'minimo8car',
        'full_name': 'Ana Pérez',
        'age': 20,
        'sex': 'prefiero_no_decir',
        'career': 'TI',
        'terms_version': '2026-12-06',
        'terms_accepted': true,
      });
    });
  });

  group('errores', () {
    test('códigos del contrato con mensaje propio', () {
      for (final (status, detail, code) in [
        (409, 'email_taken', ApiErrorCode.emailTaken),
        (401, 'invalid_credentials', ApiErrorCode.invalidCredentials),
        (422, 'terms_not_accepted', ApiErrorCode.termsNotAccepted),
        (422, 'validation_error', ApiErrorCode.validationError),
        (401, 'unauthorized', ApiErrorCode.unauthorized),
        (403, 'forbidden', ApiErrorCode.forbidden),
        (404, 'not_found', ApiErrorCode.notFound),
        (429, 'too_many_attempts', ApiErrorCode.tooManyAttempts),
      ]) {
        final e = ApiException.fromResponse(status, {
          'detail': detail,
          'message': 'Texto del servidor',
        });
        expect(e.code, code);
        expect(e.status, status);
        expect(e.message, isNotEmpty);
      }
    });

    test('validation_error usa el mensaje del servidor', () {
      final e = ApiException.fromResponse(422, {
        'detail': 'validation_error',
        'message': 'La edad debe estar entre 16 y 99.',
      });
      expect(e.message, 'La edad debe estar entre 16 y 99.');
    });

    test('términos viejos: el mensaje del servidor pide actualizar', () {
      final e = ApiException.fromResponse(422, {
        'detail': 'terms_not_accepted',
        'message': 'Actualiza la app para aceptar los términos vigentes.',
      });
      expect(e.code, ApiErrorCode.termsNotAccepted);
      expect(e.message, contains('Actualiza la app'));
      // Sin mensaje del servidor queda el propio.
      expect(
        ApiException.fromResponse(422, {
          'detail': 'terms_not_accepted',
        }).message,
        ApiErrorCode.termsNotAccepted.defaultMessage,
      );
    });

    test('códigos extra del servidor', () {
      expect(
        ApiException.fromResponse(405, {'detail': 'method_not_allowed'}).code,
        ApiErrorCode.server,
      );
      expect(
        ApiException.fromResponse(500, {'detail': 'error'}).code,
        ApiErrorCode.server,
      );
      // El mensaje del servidor no reemplaza el de credenciales.
      expect(
        ApiException.fromResponse(401, {
          'detail': 'invalid_credentials',
          'message': 'x',
        }).message,
        ApiErrorCode.invalidCredentials.defaultMessage,
      );
    });

    test('sin cuerpo: se deduce del código HTTP', () {
      expect(
        ApiException.fromResponse(401, null).code,
        ApiErrorCode.unauthorized,
      );
      expect(ApiException.fromResponse(500, 'x').code, ApiErrorCode.server);
      expect(
        ApiException.fromResponse(429, null).code,
        ApiErrorCode.tooManyAttempts,
      );
      expect(ApiException.fromResponse(422, null).message, isNotEmpty);
      expect(ApiException.fromResponse(503, null).isTransient, isTrue);
      expect(ApiException.fromResponse(404, null).isTransient, isFalse);
    });

    test('mensajes en español sin términos técnicos', () {
      for (final c in ApiErrorCode.values) {
        expect(c.defaultMessage, endsWith('.'));
        expect(c.defaultMessage.toLowerCase(), isNot(contains('http')));
        expect(c.defaultMessage.toLowerCase(), isNot(contains('error')));
      }
    });
  });

  group('términos', () {
    test('versión y texto completo', () {
      expect(termsVersion, '2026-12-06');
      expect(termsSections, hasLength(9));
      final text = termsPlainText;
      for (final fragment in [
        'Finalidad académica',
        'No es un diagnóstico',
        'Arts. 4, 25 y 26',
        'Borrar mi cuenta y mis datos',
        'LOPDP, Art. 8',
        'argon2',
        'no afecta tus calificaciones',
      ]) {
        expect(text, contains(fragment));
      }
      expect(
        termsCheckboxLabel,
        'He leído y acepto los términos y condiciones',
      );
    });
  });

  group('configuración', () {
    test('sin API_URL la cuenta queda desactivada', () {
      expect(ApiConfig.fromEnvironment.enabled, isFalse);
      expect(ApiConfig.disabled.enabled, isFalse);
      expect(const ApiConfig('  ').enabled, isFalse);
    });

    test('quita la barra final', () {
      const c = ApiConfig(' http://192.168.1.10:8000/ ');
      expect(c.enabled, isTrue);
      expect(c.baseUrl, 'http://192.168.1.10:8000');
    });
  });
}
