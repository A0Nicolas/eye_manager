import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/calibration/domain/distance_estimator.dart';
import 'package:eye_manager/features/calibration/presentation/calibration_screen.dart';
import 'package:eye_manager/features/calibration/presentation/distance_check_view.dart';
import 'package:eye_manager/features/calibration/presentation/ruler_adjust_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

const _sec = Duration(seconds: 1);

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(key: UniqueKey(), theme: buildAppTheme(), home: home),
  );
  await tester.pump(_sec);
}

/// Pasa el tiempo en pasos cortos, sin saltarse ningún temporizador.
Future<void> _wait(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _wait(tester, 800);
}

Finder _button(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(FilledButton));

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(_button(label)).onPressed != null;

Future<void> _lifecycle(WidgetTester tester, AppLifecycleState s) async {
  tester.binding.handleAppLifecycleStateChanged(s);
  await tester.pump();
}

Future<void> _background(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    await _lifecycle(tester, s);
  }
}

Future<void> _foreground(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    await _lifecycle(tester, s);
  }
}

void main() {
  late FakeDevice device;
  late FakeMonitor monitor;
  late List<CalibrationResult> done;

  setUp(() {
    device = FakeDevice();
    monitor = FakeMonitor();
    done = [];
  });

  Widget screen() => CalibrationScreen(
    monitor: monitor,
    device: device,
    onDone: done.add,
    onExit: () {},
  );

  Future<void> live(WidgetTester tester) async {
    await _pump(tester, screen());
    await _tap(tester, find.text('Permitir cámara y medir'));
  }

  Future<void> demo(WidgetTester tester) async {
    await _tap(tester, find.byType(Switch));
    await _tap(tester, find.text('Activar modo demo'));
  }

  group('calibración', () {
    testWidgets('explica el permiso antes de pedirlo', (tester) async {
      await _pump(tester, screen());
      expect(find.textContaining('te pedirá permiso'), findsOneWidget);
      expect(monitor.starts, 0);
      await _tap(tester, find.text('Permitir cámara y medir'));
      expect(monitor.starts, 1);
      expect(device.applied, 1.0);
    });

    testWidgets('habilita tras 1,5 s con todo correcto', (tester) async {
      await live(tester);
      expect(_enabled(tester, 'Continuar'), isFalse);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1400);
      expect(_enabled(tester, 'Continuar'), isFalse);
      await _wait(tester, 200);
      expect(_enabled(tester, 'Continuar'), isTrue);
      await _tap(tester, find.text('Continuar'));
      final r = done.single;
      expect((r.distanceCm, r.lux, r.brightness, r.demo), (40, 300, 1, false));
      expect(r.valid, isTrue);
      expect((monitor.stops, monitor.disposes), (0, 0));
    });

    testWidgets('una interrupción reinicia la espera', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1300);
      monitor.emit(DistanceStatus.faceTurned);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1300);
      expect(_enabled(tester, 'Continuar'), isFalse);
      await _wait(tester, 300);
      expect(_enabled(tester, 'Continuar'), isTrue);
      monitor.emit(DistanceStatus.tooFar, 45.1);
      await tester.pump();
      expect(_enabled(tester, 'Continuar'), isFalse);
    });

    for (final (cm, ok) in [
      (34.9, false),
      (35.0, true),
      (45.0, true),
      (45.1, false),
    ]) {
      testWidgets('bloqueo estricto a $cm cm', (tester) async {
        await live(tester);
        // Aunque el monitor diga ok, se comprueba el valor.
        monitor.emit(DistanceStatus.ok, cm);
        await _wait(tester, 2000);
        expect(_enabled(tester, 'Continuar'), ok);
      });
    }

    for (final (lx, ok) in [
      (149.0, false),
      (150.0, true),
      (450.0, true),
      (451.0, false),
    ]) {
      testWidgets('bloqueo estricto con $lx lx', (tester) async {
        device.initialLux = lx;
        await live(tester);
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2500);
        expect(_enabled(tester, 'Continuar'), ok);
      });
    }

    testWidgets('cubrir el sensor bloquea aunque solo avise una vez', (
      tester,
    ) async {
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2000);
      expect(_enabled(tester, 'Continuar'), isTrue);
      device.lux$!.add(0);
      await _wait(tester, 1000);
      expect(_enabled(tester, 'Continuar'), isFalse);
      expect(find.text('Poca luz'), findsOneWidget);
    });

    testWidgets('brillo que no se aplica bloquea y se avisa', (tester) async {
      device.maxBrightness = 0.6;
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2500);
      expect(_enabled(tester, 'Continuar'), isFalse);
      expect(find.text('No se pudo solicitar'), findsOneWidget);
    });

    testWidgets('si el brillo cambia, se vuelve a fijar', (tester) async {
      await live(tester);
      device.applied = 0.3;
      await _wait(tester, 1200);
      expect(device.applied, 1.0);
    });

    for (final (code, name) in [
      ('power_save', 'Ahorro de energía'),
      ('blue_light', 'Protector ocular'),
      ('extra_dim', 'Brillo extra bajo'),
      ('otro', 'otros filtros de pantalla'),
    ]) {
      testWidgets('filtro $code bloquea y se explica', (tester) async {
        device.filters = [code];
        await live(tester);
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2500);
        expect(_enabled(tester, 'Continuar'), isFalse);
        expect(find.textContaining('ajustes del teléfono: $name.'), findsOne);
        expect(find.text('Falta: el brillo.'), findsOne);
        // Se desactiva desde los ajustes rápidos, sin salir de la app.
        device.filters = [];
        await _wait(tester, 2100 + 1600);
        expect(_enabled(tester, 'Continuar'), isTrue);
        expect(find.text('Brillo solicitado al máximo'), findsOne);
      });
    }

    testWidgets('un filtro activado después vuelve a bloquear', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2000);
      expect(_enabled(tester, 'Continuar'), isTrue);
      device.filters = ['extra_dim'];
      await _wait(tester, 2200);
      expect(_enabled(tester, 'Continuar'), isFalse);
    });

    testWidgets('los filtros se releen al volver a la app', (tester) async {
      await live(tester);
      await _background(tester);
      device.filters = ['blue_light'];
      final reads = device.filterReads;
      await _foreground(tester);
      await tester.pump();
      expect(device.filterReads, reads + 1);
      expect(find.textContaining('Protector ocular.'), findsOne);
    });

    testWidgets('sin poder leer los filtros no bloquea', (tester) async {
      device.filtersThrow = true;
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2500);
      expect(_enabled(tester, 'Continuar'), isTrue);
    });

    testWidgets('avisa si hay un ajuste con regla', (tester) async {
      await live(tester);
      expect(find.textContaining('ajuste con regla activo'), findsNothing);
      monitor
        ..rulerAdjusted = true
        ..emit(DistanceStatus.ok, 40);
      await tester.pump();
      expect(find.textContaining('ajuste con regla activo'), findsOne);
    });

    for (final s in [
      DistanceStatus.starting,
      DistanceStatus.noFace,
      DistanceStatus.faceTurned,
      DistanceStatus.noPermission,
      DistanceStatus.error,
    ]) {
      testWidgets('${s.name} bloquea', (tester) async {
        await live(tester);
        // Una distancia residual no cuenta.
        monitor.emit(s, 40);
        await _wait(tester, 2500);
        expect(_enabled(tester, 'Continuar'), isFalse);
      });
    }

    testWidgets('sin sensor de luz bloquea y lo explica', (tester) async {
      device.luxThrows = true;
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2500);
      expect(_enabled(tester, 'Continuar'), isFalse);
      expect(find.text('Sin sensor'), findsOneWidget);
    });

    testWidgets('segundo plano reinicia la espera', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2000);
      expect(_enabled(tester, 'Continuar'), isTrue);
      await _background(tester);
      await _foreground(tester);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_enabled(tester, 'Continuar'), isFalse);
      await _wait(tester, 2600);
      expect(_enabled(tester, 'Continuar'), isTrue);
    });

    testWidgets('permiso negado: reintentar y ajustes', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.noPermission);
      await tester.pump();
      await _tap(tester, find.text('Abrir ajustes'));
      expect(device.settingsOpened, 1);
      await _tap(tester, find.text('Permitir cámara'));
      expect(monitor.starts, 2);
      await demo(tester);
      await _tap(tester, find.text('Continuar en modo demo'));
      expect(done.single.distanceCm, isNull);
      expect(done.single.demo, isTrue);
    });

    testWidgets('error de cámara: reintentar', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.error);
      await tester.pump();
      await _tap(tester, find.text('Reintentar'));
      expect(monitor.starts, 2);
    });

    testWidgets('demo exige confirmar', (tester) async {
      await live(tester);
      await _tap(tester, find.byType(Switch));
      expect(find.textContaining('NO VÁLIDA'), findsOneWidget);
      await _tap(tester, find.text('Cancelar'));
      expect(_enabled(tester, 'Continuar'), isFalse);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('demo marca la sesión aunque todo se cumpla', (tester) async {
      await live(tester);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2000);
      await demo(tester);
      await _tap(tester, find.text('Continuar en modo demo'));
      final r = done.single;
      expect(r.demo, isTrue);
      expect(r.conditionsMet, isTrue);
      expect(r.valid, isFalse);
    });

    testWidgets('demo guarda medidas reales fuera de rango', (tester) async {
      device.initialLux = 90;
      await live(tester);
      monitor.emit(DistanceStatus.tooFar, 60);
      await demo(tester);
      await _tap(tester, find.text('Continuar en modo demo'));
      expect((done.single.distanceCm, done.single.lux), (60, 90));
    });

    testWidgets('demo sin cámara, sensor ni brillo', (tester) async {
      device
        ..luxThrows = true
        ..brightnessThrows = true;
      await _pump(tester, screen());
      await demo(tester);
      expect(monitor.starts, 0);
      await _tap(tester, find.text('Continuar en modo demo'));
      final r = done.single;
      expect((r.distanceCm, r.lux, r.brightness), (null, null, null));
      expect(r.demo, isTrue);
    });

    testWidgets('quitar el demo vuelve a bloquear y pide la cámara', (
      tester,
    ) async {
      await _pump(tester, screen());
      await demo(tester);
      await _tap(tester, find.byType(Switch));
      expect(monitor.starts, 1);
      expect(_enabled(tester, 'Continuar'), isFalse);
    });

    testWidgets('da acceso al ajuste con regla', (tester) async {
      await live(tester);
      await _tap(tester, find.text('Ajustar con regla'));
      expect(find.byType(RulerAdjustScreen), findsOneWidget);
      await _tap(tester, find.text('Volver'));
      expect(find.byType(RulerAdjustScreen), findsNothing);
      expect((monitor.stops, monitor.disposes), (0, 0));
    });
  });

  group('regla', () {
    Widget ruler() => RulerAdjustScreen(monitor: monitor, device: device);
    const label = 'Estoy a 40 cm: guardar';

    EyeSample sample(double px, {bool stable = true}) =>
        EyeSample(eyeDistancePx: px, longSidePx: 1280, stable: stable);

    testWidgets('solo guarda con medida estable', (tester) async {
      await _pump(tester, ruler());
      expect(_enabled(tester, label), isFalse);
      monitor
        ..eyes = sample(160, stable: false)
        ..emit(DistanceStatus.ok, 40);
      await tester.pump();
      expect(_enabled(tester, label), isFalse);
      monitor
        ..eyes = sample(160)
        ..emit(DistanceStatus.ok, 40);
      await tester.pump();
      await _tap(tester, find.text(label));
      expect(find.textContaining('todas las evaluaciones'), findsOne);
      expect(find.textContaining('tu distancia entre ojos'), findsOne);
      expect(monitor.saved, isNull);
      // Moverse con el aviso abierto no cambia lo que se guarda.
      monitor
        ..eyes = sample(200)
        ..emit(DistanceStatus.ok, 32);
      await _tap(tester, find.text('Guardar ajuste'));
      expect(monitor.saved, closeTo(160 * 40 / (6.3 * 1280), 1e-9));
      expect(find.text('Ajuste guardado.'), findsOneWidget);
    });

    testWidgets('rechaza un valor absurdo', (tester) async {
      monitor.eyes = sample(20);
      await _pump(tester, ruler());
      await _tap(tester, find.text(label));
      expect(monitor.saved, isNull);
      expect(find.textContaining('no es creíble'), findsOneWidget);
    });

    testWidgets('cancelar no guarda', (tester) async {
      monitor.eyes = sample(160);
      await _pump(tester, ruler());
      await _tap(tester, find.text(label));
      await _tap(tester, find.text('Cancelar'));
      expect(monitor.saved, isNull);
      expect(find.text('No se guardó ningún cambio.'), findsOne);
      expect(_enabled(tester, label), isTrue);
    });

    testWidgets('lejos de la óptica: se rechaza sin preguntar', (tester) async {
      monitor
        ..accepts = false
        ..eyes = sample(160);
      await _pump(tester, ruler());
      await _tap(tester, find.text(label));
      expect(find.textContaining('no es creíble'), findsOne);
      expect(monitor.saved, isNull);
    });

    testWidgets('restablece', (tester) async {
      await _pump(tester, ruler());
      await _tap(tester, find.text('Restablecer ajuste'));
      expect(monitor.resets, 1);
    });
  });

  group('antes de cada ojo', () {
    late int ready;
    setUp(() => ready = 0);

    Widget check({
      bool demo = false,
      Eye? eye = Eye.right,
      bool coverEye = true,
    }) => DistanceCheckView(
      monitor: monitor,
      eye: eye,
      coverEye: coverEye,
      demo: demo,
      device: device,
      onReady: () => ready++,
      onExit: () {},
    );

    testWidgets('1 s de distancia correcta y luego indica el ojo', (
      tester,
    ) async {
      await _pump(tester, check());
      expect(monitor.starts, 1);
      expect(find.text('Saltar (modo demo)'), findsNothing);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 900);
      expect(find.text('Comprueba la distancia'), findsOneWidget);
      await _wait(tester, 200);
      expect(find.text('Tápate el ojo izquierdo'), findsOneWidget);
      expect(ready, 0);
      await _tap(tester, find.text('Ya lo tapé, empezar'));
      expect(ready, 1);
      await _tap(tester, find.text('Ya lo tapé, empezar'));
      expect(ready, 1);
      expect((monitor.stops, monitor.disposes), (0, 0));
    });

    for (final (lx, ok) in [
      (149.0, false),
      (150.0, true),
      (450.0, true),
      (451.0, false),
    ]) {
      testWidgets('exige luz: $lx lx', (tester) async {
        device.initialLux = lx;
        await _pump(tester, check());
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2500);
        expect(
          find.text('Tápate el ojo izquierdo').evaluate().length,
          ok ? 1 : 0,
        );
        if (!ok) {
          expect(find.text(lx < 150 ? 'Poca luz' : 'Mucha luz'), findsOne);
        }
      });
    }

    testWidgets('perder la luz reinicia la espera', (tester) async {
      await _pump(tester, check());
      device.lux$!.add(50);
      await _wait(tester, 1000);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2000);
      expect(find.text('Comprueba la distancia'), findsOne);
      device.lux$!.add(300);
      await _wait(tester, 2000);
      expect(find.text('Tápate el ojo izquierdo'), findsOne);
    });

    testWidgets('sin sensor bloquea con mensaje claro', (tester) async {
      device.luxThrows = true;
      await _pump(tester, check());
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2500);
      expect(find.text('Comprueba la distancia'), findsOne);
      expect(find.textContaining('no es posible continuar'), findsOne);
    });

    testWidgets('el sensor falla a mitad: bloquea', (tester) async {
      await _pump(tester, check());
      device.lux$!.addError(StateError('sensor'));
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 2500);
      expect(find.text('Sin sensor'), findsOne);
      expect(find.text('Comprueba la distancia'), findsOne);
    });

    testWidgets('en demo la luz no bloquea', (tester) async {
      device.initialLux = 10;
      await _pump(tester, check(demo: true));
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1100);
      expect(find.text('Tápate el ojo izquierdo'), findsOne);
    });

    testWidgets('tapado no se vigila la luz; al retroceder sí', (tester) async {
      await _pump(tester, check());
      expect(device.luxOpen, 1);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1100);
      expect(device.luxOpen, 0);
      await _wait(tester, 2000);
      expect(find.text('Tápate el ojo izquierdo'), findsOne);
      monitor.emit(DistanceStatus.tooFar, 60);
      await _wait(tester, 1100);
      expect(device.luxOpen, 1);
      await tester.pumpWidget(const SizedBox());
      expect(device.luxOpen, 0);
      expect(device.luxMax, 1);
    });

    testWidgets('segundo plano suelta el sensor y no lo duplica', (
      tester,
    ) async {
      await _pump(tester, check());
      await _background(tester);
      expect(device.luxOpen, 0);
      await _foreground(tester);
      expect((device.luxOpen, device.luxMax), (1, 1));
    });

    testWidgets('cambiar de pantalla no solapa suscripciones', (tester) async {
      await live(tester);
      expect(device.luxOpen, 1);
      // Las dos pantallas coexisten durante un cambio de etapa.
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: KeyedSubtree(key: const ValueKey(2), child: check()),
        ),
      );
      await tester.pump(_sec);
      expect((device.luxOpen, device.luxMax), (1, 1));
    });

    testWidgets('fija el brillo al montarse y al volver', (tester) async {
      device.applied = 0.2;
      await _pump(tester, check());
      expect((device.applied, device.brightnessSets), (1.0, 1));
      device.applied = 0.2;
      await _background(tester);
      expect(device.applied, 0.2);
      await _foreground(tester);
      expect((device.applied, device.brightnessSets), (1.0, 2));
    });

    group('ambos ojos', () {
      testWidgets('avisa una sola vez, sin tapar', (tester) async {
        await _pump(tester, check(eye: null, coverEye: false));
        expect(find.textContaining('ambos ojos'), findsOne);
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 900);
        expect(ready, 0);
        await _wait(tester, 200);
        expect(ready, 1);
        expect(device.luxOpen, 0);
        monitor.emit(DistanceStatus.noFace);
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2500);
        expect(ready, 1);
        expect(find.textContaining('Tápate'), findsNothing);
      });

      testWidgets('también exige la luz', (tester) async {
        device.initialLux = 100;
        await _pump(tester, check(eye: null, coverEye: false));
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2500);
        expect(ready, 0);
      });

      testWidgets('demo: Saltar avisa una sola vez', (tester) async {
        await _pump(tester, check(eye: null, coverEye: false, demo: true));
        await _tap(tester, find.text('Saltar (modo demo)'));
        await _tap(tester, find.text('Saltar (modo demo)'));
        monitor.emit(DistanceStatus.ok, 40);
        await _wait(tester, 2000);
        expect(ready, 1);
      });

      test('eye es obligatorio si se tapa un ojo', () {
        expect(() => check(eye: null), throwsAssertionError);
      });
    });

    testWidgets('ojo izquierdo: se tapa el derecho', (tester) async {
      monitor.emit(DistanceStatus.ok, 40);
      await _pump(tester, check(eye: Eye.left));
      await _wait(tester, 1100);
      expect(find.text('Tápate el ojo derecho'), findsOneWidget);
    });

    testWidgets('bloquea fuera de rango y si se interrumpe', (tester) async {
      await _pump(tester, check());
      monitor.emit(DistanceStatus.tooFar, 45.1);
      await _wait(tester, 2000);
      monitor.emit(DistanceStatus.ok, 45.1);
      await _wait(tester, 2000);
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 800);
      monitor.emit(DistanceStatus.noFace);
      await _wait(tester, 500);
      expect(find.text('Comprueba la distancia'), findsOneWidget);
    });

    testWidgets('al tapar: perder el rostro no retrocede, alejarse sí', (
      tester,
    ) async {
      await _pump(tester, check());
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1100);
      monitor.emit(DistanceStatus.noFace);
      await _wait(tester, 3000);
      expect(find.text('Tápate el ojo izquierdo'), findsOneWidget);
      monitor.emit(DistanceStatus.tooFar, 60);
      await _wait(tester, 1100);
      expect(find.text('Comprueba la distancia'), findsOneWidget);
    });

    testWidgets('salir de la app obliga a comprobar de nuevo', (tester) async {
      await _pump(tester, check());
      monitor.emit(DistanceStatus.ok, 40);
      await _wait(tester, 1100);
      await _background(tester);
      await _foreground(tester);
      await tester.pump();
      expect(find.text('Comprueba la distancia'), findsOneWidget);
    });

    testWidgets('permiso negado', (tester) async {
      await _pump(tester, check());
      monitor.emit(DistanceStatus.noPermission);
      await tester.pump();
      await _tap(tester, find.text('Abrir ajustes'));
      expect(device.settingsOpened, 1);
    });

    testWidgets('demo: permite saltar sin cámara', (tester) async {
      await _pump(tester, check(demo: true));
      expect(monitor.starts, 0);
      await _tap(tester, find.text('Saltar (modo demo)'));
      expect(find.textContaining('NO VÁLIDO'), findsOneWidget);
      await _tap(tester, find.text('Ya lo tapé, empezar'));
      expect(ready, 1);
    });
  });

  group('sin desbordes', () {
    for (final size in const [Size(384, 853), Size(320, 568)]) {
      for (final scale in const [1.0, 1.5]) {
        final where = '${size.width.round()}×${size.height.round()} x$scale';

        testWidgets('calibración $where', (tester) async {
          device.filters = ['power_save', 'blue_light', 'extra_dim', 'x'];
          monitor.rulerAdjusted = true;
          await _pump(tester, screen(), size: size, scale: scale);
          await _tap(tester, find.text('Permitir cámara y medir'));
          for (final s in DistanceStatus.values) {
            for (final lx in [0.0, 300.0, 88888.0]) {
              device.lux$!.add(lx);
              monitor.emit(s, 100);
              await _wait(tester, 1000);
              expect(tester.takeException(), isNull, reason: '$s $lx');
            }
          }
          await _tap(tester, find.byType(Switch));
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text('Activar modo demo'));
          expect(tester.takeException(), isNull);
          await _tap(tester, find.text('Continuar en modo demo'));
          expect(done, hasLength(1));
        });

        testWidgets('calibración sin nada, en demo $where', (tester) async {
          device
            ..luxThrows = true
            ..brightnessThrows = true;
          await _pump(tester, screen(), size: size, scale: scale);
          await demo(tester);
          expect(find.text('Sin sensor'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('regla $where', (tester) async {
          await _pump(
            tester,
            RulerAdjustScreen(monitor: monitor, device: device),
            size: size,
            scale: scale,
          );
          for (final s in DistanceStatus.values) {
            monitor.emit(s, 100);
            await tester.pump();
            expect(tester.takeException(), isNull, reason: '$s');
          }
          await _tap(tester, find.text('Restablecer ajuste'));
          expect(tester.takeException(), isNull);
          monitor
            ..eyes = const EyeSample(
              eyeDistancePx: 160,
              longSidePx: 1280,
              stable: true,
            )
            ..emit(DistanceStatus.ok, 40);
          await tester.pump();
          await _tap(tester, find.text('Estoy a 40 cm: guardar'));
          expect(find.text('Guardar ajuste'), findsOne);
          expect(tester.takeException(), isNull);
        });

        for (final eye in [...Eye.values, null]) {
          testWidgets('antes del ojo ${eye?.name ?? 'ambos'} $where', (
            tester,
          ) async {
            await _pump(
              tester,
              DistanceCheckView(
                monitor: monitor,
                eye: eye,
                coverEye: eye != null,
                demo: true,
                device: device,
                onReady: () {},
                onExit: () {},
              ),
              size: size,
              scale: scale,
            );
            for (final s in DistanceStatus.values) {
              for (final lx in [0.0, 88888.0]) {
                device.lux$!.add(lx);
                monitor.emit(s, 100);
                await _wait(tester, 800);
                expect(tester.takeException(), isNull, reason: '$s $lx');
              }
            }
            await _tap(tester, find.text('Saltar (modo demo)'));
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
