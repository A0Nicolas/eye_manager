import 'dart:math';
import 'dart:ui' as ui;

import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:eye_manager/features/acuity/presentation/distance_guard.dart';
import 'package:eye_manager/features/acuity/presentation/landolt_c.dart';
import 'package:eye_manager/features/contrast/domain/contrast.dart';
import 'package:eye_manager/features/contrast/presentation/contrast_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeMonitor extends DistanceMonitor {
  DistanceStatus _status = DistanceStatus.ok;
  @override
  DistanceStatus get status => _status;
  set status(DistanceStatus s) {
    _status = s;
    notifyListeners();
  }

  @override
  double? get distanceCm => switch (_status) {
    DistanceStatus.ok => 40,
    DistanceStatus.tooFar => 60,
    DistanceStatus.tooClose => 20,
    _ => null,
  };
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

const _dpr = 1.875;
const _dpi = 260.11;

void _view(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = _dpr;
  tester.view.physicalSize = size * _dpr;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

class _Harness {
  final monitor = _FakeMonitor();
  final results = <ContrastResult>[];
  var checks = 0;
  late ContrastTest test;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  bool demo = false,
  bool checkFirst = true,
  Eye eye = Eye.right,
}) async {
  _view(tester, size, scale);
  final h = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: ContrastScreen(
        eye: eye,
        dpi: _dpi,
        monitor: h.monitor,
        demo: demo,
        checkFirst: checkFirst,
        distanceCheck: (ready) {
          h.checks++;
          return Scaffold(
            body: TextButton(onPressed: ready, child: const Text('LISTO')),
          );
        },
        onDone: h.results.add,
        onExit: () {},
        random: Random(3),
        debugOnTest: (t) => h.test = t,
      ),
    ),
  );
  return h;
}

LandoltC _c(WidgetTester tester) => tester.widget(find.byType(LandoltC));

Finder _key(LandoltOrientation o) =>
    find.byKey(ValueKey(OptotypeDirection.values.byName(o.name)));

final _unsure = find.byKey(DirectionPad.unsureKey);

Future<void> _answer(WidgetTester tester, {required bool correct}) async {
  final o = _c(tester).orientation;
  final target = correct
      ? o
      : LandoltOrientation.cardinal.firstWhere((x) => x != o);
  expect(_key(target).hitTestable(), findsOneWidget);
  await tester.tap(_key(target));
  await tester.pump();
  await tester.pump(ContrastScreen.gap);
  await _skipFeedback(tester);
}

Future<void> _tapUnsure(WidgetTester tester) async {
  await tester.tap(_unsure);
  await tester.pump();
  await tester.pump(ContrastScreen.gap);
  await _skipFeedback(tester);
}

Future<void> _ready(WidgetTester tester) async {
  await tester.tap(find.text('LISTO'));
  await tester.pump();
  await tester.pump(ContrastScreen.gap);
}

/// Instrucciones y distancia: queda en la práctica.
Future<void> _start(WidgetTester tester) async {
  await tester.tap(find.text('Empezar la práctica'));
  await tester.pump();
  expect(find.byType(LandoltC), findsNothing);
  await _ready(tester);
}

/// Hasta la primera C puntuable (0,60).
Future<void> _toTest(WidgetTester tester, _Harness h) async {
  await _start(tester);
  await _answer(tester, correct: true);
  await _answer(tester, correct: true);
  expect(h.test.current.practice, isFalse);
  expect(h.test.current.levelCenti, 60);
}

void _expectCover() {
  expect(find.byType(LandoltC), findsNothing);
  expect(find.byType(DirectionPad), findsNothing);
  expect(find.byType(DistanceMeter), findsOneWidget);
  expect(find.text('Continuar').hitTestable(), findsOneWidget);
}

/// Lee el color de la C y el fondo en la imagen renderizada.
Future<(Color, Color)> _paintedColors(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('stimulus')),
  );
  late ui.Image image;
  final data = (await tester.runAsync(() async {
    image = await boundary.toImage(pixelRatio: _dpr);
    return image.toByteData();
  }))!;
  Color at(int x, int y) {
    final i = (y * image.width + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }

  final topLeft = tester.getTopLeft(find.byKey(const ValueKey('stimulus')));
  final ctr = (tester.getCenter(find.byType(LandoltC)) - topLeft) * _dpr;
  final px = contrastDiameterPx(_dpi);
  // Un punto en el centro del trazo (radio 0,4·d), opuesto a la abertura.
  final o = _c(tester).orientation;
  final a = (o.degrees + 180) * pi / 180;
  final ink = at(
    (ctr.dx + 0.4 * px * sin(a)).round(),
    (ctr.dy - 0.4 * px * cos(a)).round(),
  );
  final bg = at(2, 2);
  image.dispose();
  return (ink, bg);
}

/// Tras una práctica aparece su corrección: se continúa.
Future<void> _skipFeedback(WidgetTester tester) async {
  for (final label in ['Siguiente práctica', 'Empezar la prueba']) {
    if (find.text(label).evaluate().isNotEmpty) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(ContrastScreen.gap);
      return;
    }
  }
}

void main() {
  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('completa sin desbordes $size ×$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        await _toTest(tester, h);
        for (var i = 0; h.results.isEmpty; i++) {
          expect(i, lessThan(80), reason: 'la prueba no termina');
          final c = h.test.current;
          // Tamaño físico fijo, independiente de la letra.
          expect(
            tester.getSize(find.byType(LandoltC)).width * _dpr,
            closeTo(contrastDiameterPx(_dpi), 1e-6),
          );
          expect(_c(tester).color, Color(contrastStimulus(c.levelCenti).argb));
          final pad = tester.widget<DirectionPad>(find.byType(DirectionPad));
          expect(pad.diagonals, isFalse);
          expect(find.text('No la veo'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Observador con umbral 1,20.
          await _answer(tester, correct: c.levelCenti <= 120);
        }
        final r = h.results.single;
        expect(r.eye, Eye.right);
        expect(r.logCsCenti, 120);
        expect(r.atCeiling, isFalse);
        expect(r.ceilingLogCsCenti, contrastCeilingCenti);
        expect(r.trials.where((t) => t.practice), hasLength(2));
        expect(r.trials.where((t) => !t.practice).first.level, 60);
        expect(r.distancePauses, 0);
        expect(r.faceLost, isFalse);
        expect(r.durationMs, isNotNull);
        expect(find.byType(LandoltC), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('instrucciones y pausa sin desbordes $size ×$scale', (
        tester,
      ) async {
        final h = await _pump(tester, size: size, scale: scale);
        expect(find.textContaining('se irá aclarando'), findsOneWidget);
        expect(find.textContaining('Cuando cueste verlo'), findsOneWidget);
        expect(find.textContaining('tapado el ojo izquierdo'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _toTest(tester, h);
        h.monitor.status = DistanceStatus.tooFar;
        await tester.pump(DistanceGuard.monocularPauseDelay);
        await tester.pump();
        _expectCover();
        expect(tester.takeException(), isNull);
      });

      testWidgets('segunda explicación sin desbordes $size ×$scale', (
        tester,
      ) async {
        await _pump(tester, size: size, scale: scale);
        await _start(tester);
        await _tapUnsure(tester);
        await _tapUnsure(tester);
        expect(find.text('Vamos otra vez'), findsOneWidget);
        expect(find.text('Intentar de nuevo').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('el estímulo no depende de la escala de texto', (tester) async {
    final sizes = <double>[];
    for (final scale in [1.0, 1.5, 2.0]) {
      final h = await _pump(tester, scale: scale);
      await _toTest(tester, h);
      sizes.add(tester.getSize(find.byType(LandoltC)).width);
      await tester.pumpWidget(const SizedBox());
    }
    expect(sizes.toSet(), hasLength(1));
    expect(sizes.first * _dpr, closeTo(contrastDiameterPx(_dpi), 1e-6));
  });

  testWidgets('el color pintado coincide con contrastStimulus', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    final seen = <int>{};
    for (var i = 0; i < 40 && h.results.isEmpty; i++) {
      final level = h.test.current.levelCenti;
      if (seen.add(level)) {
        final element = tester.element(find.byType(LandoltC));
        expect(
          element.findAncestorWidgetOfExactType<RepaintBoundary>()?.key,
          const ValueKey('stimulus'),
        );
        final (ink, bg) = await _paintedColors(tester);
        final s = contrastStimulus(level);
        expect(bg, const Color(0xFFFFFFFF), reason: 'fondo blanco puro');
        expect((ink.r * 255).round(), s.r, reason: 'nivel $level, rojo');
        expect((ink.g * 255).round(), s.g, reason: 'nivel $level, verde');
        expect((ink.b * 255).round(), s.b, reason: 'nivel $level, azul');
      }
      await _answer(tester, correct: true);
    }
    expect(seen, containsAll([0, 60, 120, 195]));
  });

  testWidgets('con la distancia ya comprobada empieza sin repetirla', (
    tester,
  ) async {
    final h = await _pump(tester, checkFirst: false, eye: Eye.left);
    expect(find.textContaining('tapado el ojo derecho'), findsOneWidget);
    await tester.tap(find.text('Empezar la práctica'));
    await tester.pump();
    await tester.pump(ContrastScreen.gap);
    expect(h.checks, 0);
    expect(find.byType(LandoltC), findsOneWidget);
    expect(find.textContaining('Práctica'), findsOneWidget);
  });

  testWidgets('pausa por distancia: reanuda con otra C y la registra', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    await _answer(tester, correct: true);
    final level = h.test.current.levelCenti;
    final before = h.test.trials.length;
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(DistanceGuard.monocularPauseDelay);
    await tester.pump();
    _expectCover();
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    expect(find.text('LISTO'), findsOneWidget);
    h.monitor.status = DistanceStatus.ok;
    await _ready(tester);
    expect(h.test.trials, hasLength(before));
    expect(h.test.current.levelCenti, level);
    await _answer(tester, correct: true);
    expect(h.test.trials.last.afterPause, isTrue);
    // Termina para leer el resultado.
    for (var i = 0; h.results.isEmpty; i++) {
      expect(i, lessThan(80));
      await _answer(tester, correct: false);
    }
    expect(h.results.single.distancePauses, 1);
  });

  testWidgets('pausa pedida por el estudiante no cuenta como distancia', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    await tester.tap(find.byTooltip('Pausa'));
    await tester.pump();
    _expectCover();
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    await _ready(tester);
    expect(find.byType(LandoltC), findsOneWidget);
    for (var i = 0; h.results.isEmpty; i++) {
      expect(i, lessThan(80));
      await _tapUnsure(tester);
    }
    expect(h.results.single.distancePauses, 0);
  });

  for (final demo in [false, true]) {
    testWidgets('segundo plano pausa y reemplaza la C (demo $demo)', (
      tester,
    ) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final h = await _pump(tester, demo: demo);
      await _toTest(tester, h);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
      expect(find.byType(LandoltC), findsNothing);
      if (!demo) expect(find.byType(DistanceMeter), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      await _ready(tester);
      expect(find.byType(LandoltC), findsOneWidget);
      await _answer(tester, correct: true);
      expect(h.test.trials.last.afterPause, isTrue);
    });
  }

  testWidgets('falla la práctica dos veces → sin puntaje', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    await _tapUnsure(tester);
    await _tapUnsure(tester);
    expect(find.text('Vamos otra vez'), findsOneWidget);
    // Sin vigilar la distancia mientras lee la explicación.
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(DistanceGuard.monocularPauseDelay);
    expect(find.text('Vamos otra vez'), findsOneWidget);
    h.monitor.status = DistanceStatus.ok;
    await tester.tap(find.text('Intentar de nuevo'));
    await tester.pump();
    await tester.pump(ContrastScreen.gap);
    expect(find.textContaining('Práctica'), findsOneWidget);
    await _answer(tester, correct: true);
    await _tapUnsure(tester);
    final r = h.results.single;
    expect(r.logCsCenti, isNull);
    expect(r.trials, hasLength(4));
    expect(r.trials.every((t) => t.practice), isTrue);
  });

  testWidgets('aprueba todo: techo', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    for (var i = 0; h.results.isEmpty; i++) {
      expect(i, lessThan(80));
      await _answer(tester, correct: true);
    }
    final r = h.results.single;
    expect(r.logCsCenti, contrastCeilingCenti);
    expect(r.atCeiling, isTrue);
  });

  testWidgets('toque doble durante el blanco: se ignora', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    final o = _c(tester).orientation;
    await tester.tap(_key(o));
    await tester.pump();
    await tester.tap(_unsure, warnIfMissed: false);
    await tester.pump(ContrastScreen.gap);
    expect(h.test.trials.where((t) => !t.practice), hasLength(1));
  });
}
