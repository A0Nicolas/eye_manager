import 'dart:math';
import 'dart:ui' as ui;

import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:eye_manager/features/acuity/domain/acuity_engine.dart';
import 'package:eye_manager/features/acuity/presentation/acuity_screen.dart';
import 'package:eye_manager/features/acuity/presentation/distance_guard.dart';
import 'package:eye_manager/features/acuity/presentation/landolt_c.dart';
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

  /// Distancia coherente con el estado: fuera de rango queda más allá de
  /// ±15 % (la pantalla vigila en modo monocular). [cm] la fija a mano.
  double? cm;
  @override
  double? get distanceCm =>
      cm ??
      switch (_status) {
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

/// Con un ojo tapado, fuera de rango pausa a los 3 s; la cámara sin medir,
/// a los 0,8 s.
Duration _delay(DistanceStatus s) =>
    s == DistanceStatus.tooClose || s == DistanceStatus.tooFar
    ? DistanceGuard.monocularPauseDelay
    : DistanceGuard.pauseDelay;

void _view(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = _dpr;
  tester.view.physicalSize = size * _dpr;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

class _Harness {
  final monitor = _FakeMonitor();
  final results = <AcuityResult>[];
  var exits = 0;
  late AcuityEngine engine;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  bool demo = false,
}) async {
  _view(tester, size, scale);
  final h = _Harness();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: AcuityScreen(
        eye: Eye.right,
        dpi: _dpi,
        monitor: h.monitor,
        demo: demo,
        distanceCheck: (ready) => Scaffold(
          body: TextButton(onPressed: ready, child: const Text('LISTO')),
        ),
        onDone: h.results.add,
        onExit: () => h.exits++,
        random: Random(3),
        debugOnEngine: (e) => h.engine = e,
      ),
    ),
  );
  return h;
}

LandoltC _c(WidgetTester tester) => tester.widget(find.byType(LandoltC));

Finder _key(LandoltOrientation o) =>
    find.byKey(ValueKey(OptotypeDirection.values.byName(o.name)));

final _unsure = find.byKey(DirectionPad.unsureKey);

/// Toca una respuesta (acierto o fallo entre las opciones disponibles) y
/// verifica que el botón está a la vista.
Future<void> _answer(
  WidgetTester tester,
  _Harness h, {
  required bool correct,
}) async {
  final o = _c(tester).orientation;
  final options = LandoltOrientation.options(h.engine.current.choices);
  final target = correct ? o : options.firstWhere((x) => x != o);
  expect(_key(target).hitTestable(), findsOneWidget);
  await tester.tap(_key(target));
  await tester.pump();
  await tester.pump(AcuityScreen.gap);
  await _skipFeedback(tester);
}

Future<void> _tapUnsure(WidgetTester tester) async {
  await tester.tap(_unsure);
  await tester.pump();
  await tester.pump(AcuityScreen.gap);
  await _skipFeedback(tester);
}

Future<void> _ready(WidgetTester tester) async {
  await tester.tap(find.text('LISTO'));
  await tester.pump();
  await tester.pump(AcuityScreen.gap);
}

/// Introducción y comprobación de distancia: queda en la práctica.
Future<void> _start(WidgetTester tester) async {
  await tester.tap(find.text('Empezar la práctica'));
  await tester.pump();
  expect(find.byType(LandoltC), findsNothing);
  await _ready(tester);
}

/// Hasta el primer optotipo puntuable (localización en 0,5).
Future<void> _toTest(WidgetTester tester, _Harness h) async {
  await _start(tester);
  await _answer(tester, h, correct: true);
  await _answer(tester, h, correct: true);
  expect(h.engine.current.kind, AcuityTrialKind.locate);
}

/// Responde como un observador con umbral [threshold] (centésimas) hasta
/// terminar; null = falla todo.
Future<void> _finish(WidgetTester tester, _Harness h, {int? threshold}) async {
  for (var i = 0; h.results.isEmpty; i++) {
    expect(i, lessThan(80), reason: 'la prueba no termina');
    final level = h.engine.current.levelCenti;
    await _answer(tester, h, correct: threshold != null && level >= threshold);
  }
}

void _expectCover() {
  expect(find.byType(LandoltC), findsNothing);
  expect(find.byType(DirectionPad), findsNothing);
  expect(find.byType(DistanceMeter), findsOneWidget);
  expect(find.text('Continuar').hitTestable(), findsOneWidget);
}

/// Pausa por [s] y vuelve tras comprobar la distancia.
Future<void> _pauseAndResume(
  WidgetTester tester,
  _Harness h,
  DistanceStatus s,
) async {
  h.monitor.status = s;
  await tester.pump(_delay(s));
  await tester.pump();
  _expectCover();
  await tester.tap(find.text('Continuar'));
  await tester.pump();
  h.monitor.status = DistanceStatus.ok;
  await _ready(tester);
}

/// Tras una práctica aparece su corrección: se continúa.
Future<void> _skipFeedback(WidgetTester tester) async {
  for (final label in ['Siguiente práctica', 'Empezar la prueba']) {
    if (find.text(label).evaluate().isNotEmpty) {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(AcuityScreen.gap);
      return;
    }
  }
}

void main() {
  group('render', () {
    // La pantalla actual solo usa las 4 direcciones principales.
    for (final o in LandoltOrientation.cardinal) {
      for (final tenths in [0, 10]) {
        testWidgets('abertura $o en $tenths', (tester) async {
          _view(tester, const Size(384, 853), 1.5);
          final px = optotypeDiameterPx(tenths, 260.11);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              home: RepaintBoundary(
                key: boundary,
                child: ColoredBox(
                  color: AppColors.testWhite,
                  child: Center(
                    child: LandoltC(diameterPx: px, orientation: o),
                  ),
                ),
              ),
            ),
          );
          expect(
            tester.getSize(find.byType(LandoltC)).width * _dpr,
            closeTo(px, 1e-6),
          );
          final box =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          late ui.Image image;
          final data = (await tester.runAsync(() async {
            image = await box.toImage(pixelRatio: _dpr);
            return image.toByteData();
          }))!;
          final w = image.width;
          int lum(int x, int y) => data.getUint8((y * w + x) * 4);
          // Centro = promedio de la tinta esperada: el píxel más cercano.
          final ctr = tester.getCenter(find.byType(LandoltC)) * _dpr;
          final cx = (ctr.dx - 0.5).round(), cy = (ctr.dy - 0.5).round();
          expect(lum(cx, cy), greaterThan(200));
          final r = (px * 0.4).round();
          const dirs = {
            LandoltOrientation.up: (0, -1),
            LandoltOrientation.right: (1, 0),
            LandoltOrientation.down: (0, 1),
            LandoltOrientation.left: (-1, 0),
          };
          for (final e in dirs.entries) {
            final (dx, dy) = e.value;
            final v = lum(cx + dx * r, cy + dy * r);
            expect(v, e.key == o ? greaterThan(200) : lessThan(90));
          }
          // Extensión, contraste medio y simetría respecto del eje de abertura.
          final reach = px.ceil();
          var ink = 0.0;
          final (ax, ay) = dirs[o]!;
          for (var u = -reach; u <= reach; u++) {
            for (var v = -reach; v <= reach; v++) {
              final a = lum(cx + u * ax - v * ay, cy + u * ay + v * ax);
              final b = lum(cx + u * ax + v * ay, cy + u * ay - v * ax);
              expect((a - b).abs(), lessThan(24));
              ink += (255 - a) / 255;
              if (sqrt(u * u + v * v) > px / 2 + 1.5) expect(a, 255);
            }
          }
          // Área: anillo 0,16·π·d² menos la abertura, casi d²/25.
          expect(ink, closeTo(px * px * (0.16 * pi - 0.04), px * px * 0.03));
          image.dispose();
        });
      }
    }
  });

  testWidgets('diagonales: la abertura está en su dirección', (tester) async {
    for (final o in LandoltOrientation.values.where((o) => o.diagonal)) {
      _view(tester, const Size(384, 853), 1);
      final px = optotypeDiameterPxCenti(100, _dpi);
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: boundary,
            child: ColoredBox(
              color: AppColors.testWhite,
              child: Center(
                child: LandoltC(diameterPx: px, orientation: o),
              ),
            ),
          ),
        ),
      );
      final box =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      late ui.Image image;
      final data = (await tester.runAsync(() async {
        image = await box.toImage(pixelRatio: _dpr);
        return image.toByteData();
      }))!;
      int lum(int x, int y) => data.getUint8((y * image.width + x) * 4);
      final ctr = tester.getCenter(find.byType(LandoltC)) * _dpr;
      final r = px * 0.4;
      for (final other in LandoltOrientation.values) {
        final a = other.degrees * pi / 180;
        final x = (ctr.dx + r * sin(a)).round();
        final y = (ctr.dy - r * cos(a)).round();
        expect(
          lum(x, y),
          other == o ? greaterThan(200) : lessThan(90),
          reason: '$o vista hacia $other',
        );
      }
      image.dispose();
    }
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('completa sin desbordes $size x$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        await _toTest(tester, h);
        var sawFour = false;
        for (var i = 0; h.results.isEmpty; i++) {
          expect(i, lessThan(80));
          final c = h.engine.current;
          expect(
            tester.getSize(find.byType(LandoltC)).width * _dpr,
            closeTo(optotypeDiameterPxCenti(c.levelCenti, _dpi), 1e-6),
          );
          // Sin avisos que delaten el tamaño: las diagonales se deshabilitan.
          expect(
            tester.widget<DirectionPad>(find.byType(DirectionPad)).diagonals,
            c.choices == 8,
          );
          sawFour |= c.choices == 4;
          expect(tester.takeException(), isNull);
          await _answer(tester, h, correct: c.levelCenti >= 30);
        }
        expect(sawFour, isTrue);
        final r = h.results.single;
        expect(r.eye, Eye.right);
        expect(r.logMarCenti, isNotNull);
        expect(r.ciLowCenti, isNotNull);
        expect(r.ciHighCenti, greaterThanOrEqualTo(r.ciLowCenti!));
        expect(r.trials.where((t) => t.practice), hasLength(2));
        expect(r.trials.where((t) => t.control), hasLength(2));
        expect(r.durationMs, isNotNull);
        expect(r.faceLost, isFalse);
        expect(r.distancePauses, 0);
        expect(find.byType(LandoltC), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('pausa sin desbordes $size x$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        await _toTest(tester, h);
        h.monitor.status = DistanceStatus.tooFar;
        await tester.pump(DistanceGuard.monocularPauseDelay);
        await tester.pump();
        _expectCover();
        expect(tester.takeException(), isNull);
      });

      testWidgets('segunda explicación sin desbordes $size x$scale', (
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

  testWidgets('la práctica va después de comprobar la distancia', (
    tester,
  ) async {
    final h = await _pump(tester);
    await tester.tap(find.text('Empezar la práctica'));
    await tester.pump();
    expect(find.text('LISTO'), findsOneWidget);
    expect(find.byType(LandoltC), findsNothing);
    await _ready(tester);
    expect(find.textContaining('Práctica'), findsOneWidget);
    expect(h.engine.current.kind, AcuityTrialKind.practice);
    // Con la vigilancia activa: alejarse pausa también la práctica.
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(DistanceGuard.monocularPauseDelay);
    await tester.pump();
    _expectCover();
  });

  testWidgets('contador de optotipos', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    expect(find.text('Ojo derecho · Anillo 1 de ~20'), findsOneWidget);
    await _answer(tester, h, correct: true);
    expect(find.text('Ojo derecho · Anillo 2 de ~20'), findsOneWidget);
  });

  testWidgets('falla la práctica dos veces → peor que 1,0', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    await _tapUnsure(tester);
    await _tapUnsure(tester);
    expect(find.text('Vamos otra vez'), findsOneWidget);
    expect(find.byType(LandoltC), findsNothing);
    // Sin vigilar la distancia mientras lee la explicación.
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Vamos otra vez'), findsOneWidget);
    h.monitor.status = DistanceStatus.ok;
    await tester.tap(find.text('Intentar de nuevo'));
    await tester.pump();
    await tester.pump(AcuityScreen.gap);
    expect(find.textContaining('Práctica'), findsOneWidget);
    await _tapUnsure(tester);
    expect(h.results, isEmpty);
    await _tapUnsure(tester);
    final r = h.results.single;
    expect(r.logMarCenti, isNull);
    expect(r.ciLowCenti, isNull);
    expect(r.trials, hasLength(4));
    expect(r.trials.every((t) => t.practice), isTrue);
  });

  testWidgets('tras la segunda explicación, un acierto basta', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    await _tapUnsure(tester);
    await _tapUnsure(tester);
    await tester.tap(find.text('Intentar de nuevo'));
    await tester.pump();
    await tester.pump(AcuityScreen.gap);
    await _tapUnsure(tester);
    await _answer(tester, h, correct: true);
    expect(h.engine.current.kind, AcuityTrialKind.locate);
    expect(find.textContaining('Anillo 1'), findsOneWidget);
  });

  testWidgets('falla todo: peor que 1,0 como 1,10, con controles', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    await _finish(tester, h);
    final r = h.results.single;
    expect(r.logMarCenti, 110);
    expect(r.catchFailed, 2);
  });

  testWidgets('cada ensayo guarda respuesta, tiempo y opciones', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    await tester.pump(const Duration(milliseconds: 700));
    await _tapUnsure(tester);
    final t = h.engine.trials.last;
    expect(t.response, isNull);
    expect(t.correct, isFalse);
    expect(t.rtMs, greaterThanOrEqualTo(700));
    expect(t.choices, 8);
    expect(t.afterPause, isFalse);
  });

  testWidgets('8 flechas con su nombre; diagonales no disponibles con 4', (
    tester,
  ) async {
    final sem = tester.ensureSemantics();
    final h = await _pump(tester);
    await _toTest(tester, h);
    for (final o in LandoltOrientation.values) {
      expect(
        find.bySemanticsLabel('Abertura hacia ${o.label}'),
        findsOneWidget,
      );
    }
    expect(find.bySemanticsLabel('No la distingo'), findsOneWidget);
    // Acierta todo hasta llegar a un nivel con solo 4 opciones.
    for (var i = 0; h.engine.current.choices == 8; i++) {
      expect(i, lessThan(40));
      await _answer(tester, h, correct: true);
    }
    final n = h.engine.trials.length;
    for (final o in LandoltOrientation.values.where((o) => o.diagonal)) {
      expect(
        find.bySemanticsLabel(
          'Abertura hacia ${o.label}, no disponible en este tamaño',
        ),
        findsOneWidget,
      );
      await tester.tap(_key(o));
      await tester.pump(AcuityScreen.gap);
    }
    expect(h.engine.trials, hasLength(n));
    sem.dispose();
  });

  testWidgets('acierto y fallo se ven igual', (tester) async {
    Future<List<String?>> texts(bool correct) async {
      await tester.pumpWidget(const SizedBox());
      final h = await _pump(tester);
      await _toTest(tester, h);
      await _answer(tester, h, correct: correct);
      return [
        for (final t in tester.widgetList<Text>(find.byType(Text))) t.data,
      ];
    }

    expect(await texts(true), await texts(false));
  });

  for (final s in [
    DistanceStatus.tooClose,
    DistanceStatus.tooFar,
    DistanceStatus.error,
    DistanceStatus.noPermission,
  ]) {
    testWidgets('$s pausa a tiempo y se reanuda por distanceCheck', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _toTest(tester, h);
      await _answer(tester, h, correct: true);
      final level = h.engine.current.levelCenti;
      h.monitor.status = s;
      await tester.pump(_delay(s) - const Duration(milliseconds: 1));
      expect(find.byType(LandoltC), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      _expectCover();
      // La tapa no se quita sola, y "Continuar" nunca se bloquea.
      for (final now in DistanceStatus.values) {
        h.monitor.status = now;
        await tester.pump(const Duration(seconds: 3));
        _expectCover();
        expect(
          tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
          isNotNull,
        );
      }
      h.monitor.status = DistanceStatus.noFace;
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      expect(find.text('LISTO'), findsOneWidget);
      h.monitor.status = DistanceStatus.ok;
      await _ready(tester);
      // Sigue donde estaba, sin registrar nada durante la pausa.
      expect(find.textContaining('Anillo 2'), findsOneWidget);
      expect(h.engine.current.levelCenti, level);
      await _answer(tester, h, correct: true);
      expect(h.engine.trials.last.afterPause, isTrue);
      await _finish(tester, h);
      final r = h.results.single;
      final out = s == DistanceStatus.tooClose || s == DistanceStatus.tooFar;
      expect(r.distancePauses, out ? 1 : 0);
      expect(r.faceLost, !out);
      expect(r.trials.where((t) => t.afterPause), hasLength(1));
    });
  }

  testWidgets('cada pausa sortea otra figura y no registra nada', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    final seen = {_c(tester).orientation};
    for (var i = 0; i < 12; i++) {
      await _pauseAndResume(tester, h, DistanceStatus.tooClose);
      seen.add(_c(tester).orientation);
    }
    expect(seen.length, greaterThan(3));
    expect(h.engine.trials.where((t) => !t.practice), isEmpty);
    expect(find.textContaining('Anillo 1'), findsOneWidget);
  });

  testWidgets('pausa durante un control: lo vuelve a mostrar', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    for (var i = 0; h.engine.current.kind != AcuityTrialKind.control; i++) {
      expect(i, lessThan(40));
      await _answer(tester, h, correct: true);
    }
    // Un control se ve igual que cualquier optotipo.
    expect(find.textContaining('Anillo'), findsOneWidget);
    await _pauseAndResume(tester, h, DistanceStatus.tooFar);
    expect(h.engine.current.kind, AcuityTrialKind.control);
    await _answer(tester, h, correct: false);
    expect(h.engine.trials.last.control, isTrue);
    expect(h.engine.trials.last.afterPause, isTrue);
    await _finish(tester, h, threshold: 0);
    expect(h.results.single.catchFailed, 1);
    expect(h.results.single.trials.where((t) => t.control), hasLength(2));
  });

  testWidgets('pausa manual: no cuenta como pausa por distancia', (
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
    await _answer(tester, h, correct: true);
    expect(h.engine.trials.last.afterPause, isTrue);
    await _finish(tester, h);
    expect(h.results.single.distancePauses, 0);
  });

  for (final s in [DistanceStatus.tooClose, DistanceStatus.tooFar]) {
    testWidgets('ignora respuestas en $s, salvo en demo', (tester) async {
      for (final demo in [false, true]) {
        await tester.pumpWidget(const SizedBox());
        final h = await _pump(tester, demo: demo);
        await _toTest(tester, h);
        final n = h.engine.trials.length;
        h.monitor.status = s;
        await _answer(tester, h, correct: true);
        await tester.tap(_unsure);
        await tester.pump(AcuityScreen.gap);
        expect(h.engine.trials, hasLength(demo ? n + 2 : n));
      }
    });
  }

  testWidgets('starting sostenido 2 s pausa y marca faceLost', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    h.monitor.status = DistanceStatus.starting;
    await tester.pump(const Duration(milliseconds: 1999));
    expect(find.byType(LandoltC), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    _expectCover();
    await tester.tap(find.text('Continuar'));
    await tester.pump();
    h.monitor.status = DistanceStatus.ok;
    await _ready(tester);
    await _finish(tester, h);
    expect(h.results.single.faceLost, isTrue);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('starting breve no pausa ni marca faceLost', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    h.monitor.status = DistanceStatus.starting;
    await tester.pump(const Duration(milliseconds: 1999));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump(const Duration(seconds: 3));
    await _finish(tester, h);
    expect(h.results.single.faceLost, isFalse);
  });

  testWidgets('alternar error e inicio no evita la pausa', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    for (var i = 0; i < 4; i++) {
      h.monitor.status = i.isEven
          ? DistanceStatus.starting
          : DistanceStatus.error;
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump();
    _expectCover();
  });

  for (final demo in [false, true]) {
    testWidgets('segundo plano pausa (demo $demo)', (tester) async {
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      final h = await _pump(tester, demo: demo);
      await _toTest(tester, h);
      await _answer(tester, h, correct: true);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
        await tester.pump();
        expect(find.byType(LandoltC), findsOneWidget);
      }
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
      expect(find.byType(DistanceMeter), demo ? findsNothing : findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      await _ready(tester);
      expect(find.textContaining('Anillo 2'), findsOneWidget);
      await _finish(tester, h);
      expect(h.results.single.distancePauses, 0);
      expect(h.results.single.faceLost, isFalse);
    });
  }

  testWidgets('segundo plano durante el blanco', (tester) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final h = await _pump(tester);
    await _toTest(tester, h);
    await tester.tap(_unsure);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    _expectCover();
  });

  testWidgets('toque doble: 300 ms en blanco y sin entrada', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    final n = h.engine.trials.length;
    final pad = _key(LandoltOrientation.up);
    await tester.tap(pad);
    await tester.tap(pad);
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
    expect(h.engine.trials, hasLength(n + 1));
    await tester.tap(pad, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 299));
    expect(find.byType(LandoltC), findsNothing);
    await tester.tap(pad, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(LandoltC), findsOneWidget);
    expect(h.engine.trials, hasLength(n + 1));
    expect(find.textContaining('Anillo 2'), findsOneWidget);
    // Desmontar durante el blanco no deja temporizadores.
    await tester.tap(pad);
    await tester.pumpWidget(const SizedBox());
    expect(h.results, isEmpty);
  });

  testWidgets('fuera de rango breve o alterno', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(milliseconds: 2500));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump(const Duration(milliseconds: 500));
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.text('Continuar'), findsNothing);
    // De lejos a cerca sigue siendo fuera de rango.
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
    expect(find.text('Continuar'), findsOneWidget);
  });

  // Hallazgo 5 (06/12/2026): con la mano delante de un ojo ML Kit estima mal
  // la distancia. Dentro de ±15 % de 40 cm no pausa ni rechaza respuestas.
  testWidgets('ojo tapado: fuera de rango dentro de ±15 % no pausa', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    for (final (s, cm) in [
      (DistanceStatus.tooFar, 45.0),
      (DistanceStatus.tooClose, 35.0),
    ]) {
      h.monitor
        ..cm = cm
        ..status = s;
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(LandoltC), findsOneWidget, reason: '$s $cm');
      final n = h.engine.trials.length;
      await _answer(tester, h, correct: true);
      expect(h.engine.trials, hasLength(n + 1));
    }
    h.monitor
      ..cm = null
      ..status = DistanceStatus.ok;
    await _finish(tester, h);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('ya fuera de rango al empezar', (tester) async {
    final h = await _pump(tester);
    h.monitor.status = DistanceStatus.tooFar;
    await tester.tap(find.text('Empezar la práctica'));
    await tester.pump();
    await _ready(tester);
    await tester.pump(DistanceGuard.monocularPauseDelay);
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
  });

  for (final s in [DistanceStatus.noFace, DistanceStatus.faceTurned]) {
    testWidgets('$s no pausa y marca faceLost', (tester) async {
      final h = await _pump(tester);
      await _toTest(tester, h);
      h.monitor.status = s;
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(LandoltC), findsOneWidget);
      await _finish(tester, h);
      expect(h.results.single.faceLost, isTrue);
      expect(h.results.single.distancePauses, 0);
    });
  }

  testWidgets('perder el rostro antes de la prueba no cuenta', (tester) async {
    final h = await _pump(tester);
    h.monitor.status = DistanceStatus.noFace;
    h.monitor.status = DistanceStatus.ok;
    await _toTest(tester, h);
    await _finish(tester, h);
    expect(h.results.single.faceLost, isFalse);
  });

  testWidgets('acercarse y volver antes de pausar cambia la figura', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 500));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump();
    // La figura vista de cerca desaparece y se sortea otra.
    expect(find.byType(LandoltC), findsNothing);
    await tester.pump(AcuityScreen.gap);
    expect(find.byType(LandoltC), findsOneWidget);
    expect(find.textContaining('Anillo 1'), findsOneWidget);
    await _finish(tester, h);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('ojo tapado: acercarse hasta perder el rostro no pausa', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 400));
    h.monitor.status = DistanceStatus.noFace;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byType(LandoltC), findsOneWidget);
    expect(find.text('Continuar'), findsNothing);
    // Al volver, la figura vista de cerca se cambia.
    h.monitor.status = DistanceStatus.ok;
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
    await tester.pump(AcuityScreen.gap);
    expect(find.byType(LandoltC), findsOneWidget);
    await _finish(tester, h);
    expect(h.results.single.faceLost, isTrue);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('en demo no pausa', (tester) async {
    final h = await _pump(tester, demo: true);
    await _toTest(tester, h);
    for (final s in DistanceStatus.values) {
      h.monitor.status = s;
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(LandoltC), findsOneWidget, reason: '$s');
    }
    await _finish(tester, h);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('salir, y desmontar con temporizador activo', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester, h);
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    expect(h.exits, 1);
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    h.monitor.status = DistanceStatus.ok;
    expect(tester.takeException(), isNull);
  });
}
