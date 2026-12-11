import 'package:eye_manager/app/app.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/auth/data/api_config.dart';
import 'package:eye_manager/features/auth/data/fake_auth_repository.dart';
import 'package:eye_manager/features/auth/domain/auth_repository.dart';
import 'package:eye_manager/features/auth/domain/terms.dart';
import 'package:eye_manager/features/auth/presentation/login_screen.dart';
import 'package:eye_manager/features/auth/presentation/register_screen.dart';
import 'package:eye_manager/features/auth/presentation/terms_screen.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const ana = UserProfile(
  id: 'u1',
  email: 'ana@espe.edu.ec',
  fullName: 'Ana Pérez',
  age: 20,
  sex: Sex.femenino,
  career: 'Tecnologías de la Información',
);

const form = RegistrationData(
  email: 'ana@espe.edu.ec',
  password: 'minimo8car',
  fullName: 'Ana Pérez',
  age: 20,
  sex: Sex.femenino,
  career: 'TI',
);

const sizes = [Size(320, 568), Size(384, 853)];
const scales = [1.0, 1.5];

void setView(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  setView(tester, size, scale);
  await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// El botón, no el título de la barra.
Future<void> tapLogin(WidgetTester tester) async {
  final f = find.widgetWithText(FilledButton, 'Iniciar sesión');
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Botón principal o secundario por su texto.
T button<T extends Widget>(WidgetTester tester, String label) =>
    tester.widget<T>(find.widgetWithText(T, label));

Future<void> fillRegister(WidgetTester tester) async {
  await type(tester, 'Correo', 'Ana@espe.edu.ec');
  await type(tester, 'Contraseña', 'minimo8car');
  await type(tester, 'Confirmar contraseña', 'minimo8car');
  await type(tester, 'Nombre completo', 'Ana Pérez');
  await type(tester, 'Edad', '20');
  await type(tester, 'Carrera', 'Tecnologías de la Información');
  await tapText(tester, 'Femenino');
}

void main() {
  group('sin desbordes', () {
    final screens = <String, Widget Function()>{
      'login': () => LoginScreen(
        repository: FakeAuthRepository(),
        onSignedIn: (_) {},
        onCreateAccount: () {},
      ),
      'registro': () => RegisterScreen(onNext: (_) {}),
      'términos': () => TermsScreen(
        repository: FakeAuthRepository(),
        data: form,
        onRegistered: (_) {},
      ),
      'inicio con cuenta': () => HomeScreen(
        onStart: () {},
        onHistory: () {},
        userName: 'Maximiliano',
        onLogout: () {},
        onDeleteAccount: () async {},
      ),
    };
    for (final MapEntry(key: name, value: build) in screens.entries) {
      for (final size in sizes) {
        for (final scale in scales) {
          testWidgets('$name $size x$scale', (tester) async {
            await pumpScreen(tester, build(), size: size, scale: scale);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    for (final size in sizes) {
      for (final scale in scales) {
        testWidgets('registro con errores $size x$scale', (tester) async {
          await pumpScreen(
            tester,
            RegisterScreen(onNext: (_) {}),
            size: size,
            scale: scale,
          );
          await tapText(tester, 'Continuar');
          expect(tester.takeException(), isNull);
          expect(find.text('Escribe tu correo.'), findsOneWidget);
        });

        testWidgets('términos con error $size x$scale', (tester) async {
          final auth = FakeAuthRepository()
            ..failWith = const ApiException(ApiErrorCode.network);
          await pumpScreen(
            tester,
            TermsScreen(repository: auth, data: form, onRegistered: (_) {}),
            size: size,
            scale: scale,
          );
          await tapText(tester, termsCheckboxLabel);
          await tapText(tester, 'Crear cuenta');
          expect(tester.takeException(), isNull);
          expect(find.textContaining('No hay conexión'), findsOneWidget);
        });
      }
    }
  });

  group('inicio de sesión', () {
    testWidgets('valida y muestra el error con icono y texto', (tester) async {
      final auth = FakeAuthRepository()..addAccount(ana, 'minimo8car');
      final signed = <UserProfile>[];
      await pumpScreen(
        tester,
        LoginScreen(
          repository: auth,
          onSignedIn: signed.add,
          onCreateAccount: () {},
        ),
      );
      await tapLogin(tester);
      expect(find.text('Escribe tu correo.'), findsOneWidget);
      expect(find.text('Escribe tu contraseña.'), findsOneWidget);

      await type(tester, 'Correo', 'ana@espe.edu.ec');
      await type(tester, 'Contraseña', 'otra-clave');
      await tapLogin(tester);
      expect(find.textContaining('no son correctos'), findsOneWidget);
      final banner = find.ancestor(
        of: find.textContaining('no son correctos'),
        matching: find.byType(NoticeBanner),
      );
      expect(
        find.descendant(
          of: banner,
          matching: find.byIcon(Icons.cancel_rounded),
        ),
        findsOneWidget,
      );
      expect(signed, isEmpty);

      await type(tester, 'Contraseña', 'minimo8car');
      await tapLogin(tester);
      expect(signed.single.id, 'u1');
    });

    testWidgets('sin internet pide conectarse para entrar', (tester) async {
      final auth = FakeAuthRepository()
        ..addAccount(ana, 'minimo8car')
        ..failWith = const ApiException(ApiErrorCode.network);
      await pumpScreen(
        tester,
        LoginScreen(
          repository: auth,
          onSignedIn: (_) {},
          onCreateAccount: () {},
        ),
      );
      await type(tester, 'Correo', 'ana@espe.edu.ec');
      await type(tester, 'Contraseña', 'minimo8car');
      await tapLogin(tester);
      expect(find.text(noInternetLoginMessage), findsOneWidget);
    });

    testWidgets('bloqueo por intentos muestra cuánto esperar', (tester) async {
      final auth = FakeAuthRepository()
        ..failWith = ApiException.fromResponse(429, {
          'detail': 'too_many_attempts',
          'message': 'x',
        });
      await pumpScreen(
        tester,
        LoginScreen(
          repository: auth,
          onSignedIn: (_) {},
          onCreateAccount: () {},
        ),
      );
      await type(tester, 'Correo', 'ana@espe.edu.ec');
      await type(tester, 'Contraseña', 'minimo8car');
      await tapLogin(tester);
      expect(find.textContaining('Espera 15 minutos'), findsOneWidget);
    });

    testWidgets('mientras espera muestra la carga y bloquea', (tester) async {
      final auth = _SlowAuth();
      await pumpScreen(
        tester,
        LoginScreen(
          repository: auth,
          onSignedIn: (_) {},
          onCreateAccount: () {},
        ),
      );
      await type(tester, 'Correo', 'ana@espe.edu.ec');
      await type(tester, 'Contraseña', 'minimo8car');
      await tester.tap(find.widgetWithText(FilledButton, 'Iniciar sesión'));
      await tester.pump();
      expect(find.text('Comprobando tus datos…'), findsOneWidget);
      expect(button<FilledButton>(tester, 'Iniciar sesión').onPressed, isNull);
      auth.done();
      await tester.pumpAndSettle();
      expect(find.text('Comprobando tus datos…'), findsNothing);
    });
  });

  group('registro', () {
    testWidgets('paso 1 entrega los datos sin aceptar términos', (
      tester,
    ) async {
      final got = <RegistrationData>[];
      await pumpScreen(tester, RegisterScreen(onNext: got.add));
      await fillRegister(tester);
      await type(tester, 'Confirmar contraseña', 'distinta1');
      await tapText(tester, 'Continuar');
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      expect(got, isEmpty);

      await type(tester, 'Confirmar contraseña', 'minimo8car');
      await tapText(tester, 'Continuar');
      final d = got.single;
      expect(d.fullName, 'Ana Pérez');
      expect(d.age, 20);
      expect(d.sex, Sex.femenino);
      expect(d.termsAccepted, isFalse);
    });

    testWidgets('sin elegir sexo no avanza', (tester) async {
      final got = <RegistrationData>[];
      await pumpScreen(tester, RegisterScreen(onNext: got.add));
      await type(tester, 'Correo', 'ana@espe.edu.ec');
      await type(tester, 'Contraseña', 'minimo8car');
      await type(tester, 'Confirmar contraseña', 'minimo8car');
      await type(tester, 'Nombre completo', 'Ana Pérez');
      await type(tester, 'Edad', '15');
      await type(tester, 'Carrera', 'TI');
      await tapText(tester, 'Continuar');
      expect(
        find.text('La edad debe estar entre 16 y 99 años.'),
        findsOneWidget,
      );
      expect(find.text('Elige una opción.'), findsOneWidget);
      expect(got, isEmpty);
    });

    testWidgets('la edad solo acepta números', (tester) async {
      await pumpScreen(tester, RegisterScreen(onNext: (_) {}));
      await type(tester, 'Edad', '2a0');
      expect(find.text('20'), findsOneWidget);
    });
  });

  group('términos', () {
    testWidgets('casilla no premarcada: sin ella no se puede crear la cuenta', (
      tester,
    ) async {
      final auth = FakeAuthRepository();
      final created = <UserProfile>[];
      await pumpScreen(
        tester,
        TermsScreen(repository: auth, data: form, onRegistered: created.add),
      );
      final box = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(box.value, isFalse);
      expect(button<FilledButton>(tester, 'Crear cuenta').onPressed, isNull);
      await tester.tap(find.text('Crear cuenta'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(auth.registered, isEmpty);
      expect(created, isEmpty);

      // El texto completo está y se puede desplazar.
      expect(find.text(termsTitle), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('no afecta tus calificaciones'),
        300,
        scrollable: find.byType(Scrollable).first,
      );

      await tapText(tester, termsCheckboxLabel);
      expect(button<FilledButton>(tester, 'Crear cuenta').onPressed, isNotNull);
      // Desmarcar vuelve a bloquear.
      await tapText(tester, termsCheckboxLabel);
      expect(button<FilledButton>(tester, 'Crear cuenta').onPressed, isNull);

      await tapText(tester, termsCheckboxLabel);
      await tapText(tester, 'Crear cuenta');
      expect(auth.registered.single.termsAccepted, isTrue);
      expect(auth.registered.single.termsVersion, termsVersion);
      expect(created.single.email, 'ana@espe.edu.ec');
    });

    testWidgets('correo ya registrado', (tester) async {
      final auth = FakeAuthRepository()..addAccount(ana, 'x');
      await pumpScreen(
        tester,
        TermsScreen(repository: auth, data: form, onRegistered: (_) {}),
      );
      await tapText(tester, termsCheckboxLabel);
      await tapText(tester, 'Crear cuenta');
      expect(find.textContaining('ya tiene una cuenta'), findsOneWidget);
    });
  });

  group('puerta de entrada', () {
    Future<void> pumpApp(
      WidgetTester tester, {
      AuthRepository? auth,
      ApiConfig api = const ApiConfig('http://api.test'),
    }) async {
      setView(tester, const Size(384, 853), 1);
      await tester.pumpWidget(
        EyeManagerApp(
          repository: MemorySessionRepository(),
          api: api,
          auth: auth,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sin API_URL: inicio local, sin cuenta', (tester) async {
      await pumpApp(tester, api: ApiConfig.disabled);
      expect(find.text('Comenzar evaluación'), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.textContaining('Hola,'), findsNothing);
      expect(find.byTooltip('Menú de la cuenta'), findsNothing);
    });

    testWidgets('con API sin token: login obligatorio, sin modo demo', (
      tester,
    ) async {
      await pumpApp(tester, auth: FakeAuthRepository());
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('modo demo'), findsNothing);
      expect(find.textContaining('Probar sin cuenta'), findsNothing);
      expect(find.text('Comenzar evaluación'), findsNothing);
      expect(find.text(internetNotice), findsOneWidget);
    });

    testWidgets('con token: inicio con saludo; cerrar sesión', (tester) async {
      final auth = FakeAuthRepository(signedIn: ana);
      await pumpApp(tester, auth: auth);
      expect(find.text('Hola, Ana'), findsOneWidget);
      await tester.tap(find.byTooltip('Menú de la cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Borrar mi cuenta y mis datos'), findsOneWidget);
      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(await auth.currentToken(), isNull);
    });

    testWidgets('borrar la cuenta pide confirmación y llama a DELETE /me', (
      tester,
    ) async {
      final auth = FakeAuthRepository(signedIn: ana);
      await pumpApp(tester, auth: auth);
      Future<void> openDelete() async {
        await tester.tap(find.byTooltip('Menú de la cuenta'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Borrar mi cuenta y mis datos'));
        await tester.pumpAndSettle();
      }

      await openDelete();
      expect(find.text('¿Borrar tu cuenta y tus datos?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(auth.deleted, 0);
      expect(find.text('Hola, Ana'), findsOneWidget);

      // Sin red: avisa y la cuenta sigue abierta.
      auth.failWith = const ApiException(ApiErrorCode.network);
      await openDelete();
      await tester.tap(find.text('Borrar todo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No hay conexión'), findsOneWidget);
      expect(find.text('Hola, Ana'), findsOneWidget);

      auth.failWith = null;
      await openDelete();
      await tester.tap(find.text('Borrar todo'));
      await tester.pumpAndSettle();
      expect(auth.deleted, 1);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('registro completo hasta el inicio', (tester) async {
      final auth = FakeAuthRepository();
      await pumpApp(tester, auth: auth);
      await tapText(tester, 'Crear cuenta');
      await fillRegister(tester);
      await tapText(tester, 'Continuar');
      expect(find.byType(TermsScreen), findsOneWidget);
      await tapText(tester, termsCheckboxLabel);
      await tapText(tester, 'Crear cuenta');
      expect(find.text('Hola, Ana'), findsOneWidget);
      expect(find.byType(TermsScreen), findsNothing);
      expect(find.byType(RegisterScreen), findsNothing);
      expect(auth.registered.single.termsAccepted, isTrue);
    });

    testWidgets('token vencido: vuelve al inicio de sesión', (tester) async {
      final auth = _ExpiredAuth();
      await pumpApp(tester, auth: auth);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });
}

class _SlowAuth extends FakeAuthRepository {
  var _done = false;

  void done() => _done = true;

  @override
  Future<UserProfile> login(String email, String password) async {
    while (!_done) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return ana;
  }
}

/// Tiene token y perfil guardados, pero el servidor lo rechaza.
class _ExpiredAuth extends FakeAuthRepository {
  _ExpiredAuth() : super(signedIn: ana);

  @override
  Future<UserProfile> me() async {
    await logout();
    throw const ApiException(ApiErrorCode.unauthorized);
  }
}
