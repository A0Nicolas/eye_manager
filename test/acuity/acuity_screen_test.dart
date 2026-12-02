import 'dart:math';
import 'dart:ui' as ui;

import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:eye_manager/features/acuity/presentation/acuity_screen.dart';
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

  @override
  double? get distanceCm => 40;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

const _dpr = 1.875;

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
        dpi: 260.11,
        monitor: h.monitor,
        demo: demo,
        distanceCheck: (ready) => Scaffold(
          body: TextButton(onPressed: ready, child: const Text('LISTO')),
        ),
        onDone: h.results.add,
        onExit: () => h.exits++,
        random: Random(3),
      ),
    ),
  );
  return h;
}

LandoltC _c(WidgetTester tester) => tester.widget(find.byType(LandoltC));

Finder _key(LandoltOrientation o) =>
    find.byKey(ValueKey(OptotypeDirection.values.byName(o.name)));

/// Toca la respuesta y verifica que el botón está a la vista.
Future<void> _tap(WidgetTester tester, {required bool correct}) async {
  final o = _c(tester).orientation;
  const c = LandoltOrientation.cardinal;
  final target = correct ? o : c[(c.indexOf(o) + 1) % 4];
  expect(_key(target).hitTestable(), findsOneWidget);
  await tester.tap(_key(target));
  await tester.pump();
  await tester.pump(AcuityScreen.gap);
}

Future<void> _ready(WidgetTester tester) async {
  await tester.tap(find.text('LISTO'));
  await tester.pump();
  await tester.pump(AcuityScreen.gap);
}

void _expectCover() {
  expect(find.byType(LandoltC), findsNothing);
  expect(find.byType(DirectionPad), findsNothing);
  expect(find.byType(DistanceMeter), findsOneWidget);
  expect(find.text('Continuar').hitTestable(), findsOneWidget);
}

Future<void> _toTest(WidgetTester tester) async {
  await tester.tap(find.text('Practicar'));
  await tester.pump();
  expect(tester.takeException(), isNull);
  await _tap(tester, correct: true);
  await _ready(tester);
}

Future<void> _line(WidgetTester tester, int hits, {int of = 5}) async {
  for (var i = 0; i < of; i++) {
    await _tap(tester, correct: i < hits);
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

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('completa sin desbordes $size x$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        await _toTest(tester);
        for (var t = 10; t >= 0; t--) {
          expect(
            tester.getSize(find.byType(LandoltC)).width * _dpr,
            closeTo(optotypeDiameterPx(t, 260.11), 1e-6),
          );
          expect(
            find.textContaining('Resolución'),
            t <= 2 ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
          await _line(tester, 3);
        }
        expect(h.results.single.logMarCenti, 0);
        expect(h.results.single.eye, Eye.right);
        expect(h.results.single.faceLost, isFalse);
        expect(h.results.single.distancePauses, 0);
        expect(find.byType(LandoltC), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('pausa sin desbordes $size x$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        await _toTest(tester);
        h.monitor.status = DistanceStatus.tooFar;
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pump();
        _expectCover();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('"No la distingo" falla: resultado null tras 5', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    for (var i = 0; i < 5; i++) {
      expect(h.results, isEmpty);
      await tester.tap(find.text('No la distingo'));
      await tester.pump(AcuityScreen.gap);
    }
    expect(h.results.single.logMarCenti, isNull);
  });

  testWidgets('solo la primera línea: resultado 1,00', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    await _line(tester, 3);
    await _line(tester, 2);
    expect(h.results.single.logMarCenti, 100);
  });

  testWidgets('la práctica repite si falla y no puntúa', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Practicar'));
    await tester.pump();
    await _tap(tester, correct: false);
    expect(find.textContaining('inténtalo otra vez'), findsOneWidget);
    await _tap(tester, correct: true);
    await _ready(tester);
    expect(find.textContaining('Figura 1 de 5'), findsOneWidget);
  });

  testWidgets('acierto y fallo se ven igual', (tester) async {
    Future<List<String?>> texts(bool correct) async {
      await tester.pumpWidget(const SizedBox());
      await _pump(tester);
      await _toTest(tester);
      await _tap(tester, correct: correct);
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
    testWidgets('$s pausa a los 0,8 s y se reanuda por distanceCheck', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _toTest(tester);
      await _tap(tester, correct: true);
      h.monitor.status = s;
      await tester.pump(const Duration(milliseconds: 799));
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
      expect(find.textContaining('Figura 2 de 5'), findsOneWidget);
      // Conserva el acierto previo: con dos más aprueba la línea.
      await _line(tester, 2, of: 4);
      expect(h.results, isEmpty);
      await _line(tester, 0);
      final r = h.results.single;
      final out = s == DistanceStatus.tooClose || s == DistanceStatus.tooFar;
      expect(r.logMarCenti, 100);
      expect(r.distancePauses, out ? 1 : 0);
      expect(r.faceLost, !out);
    });
  }

  testWidgets('cada pausa sortea otro optotipo', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    final seen = <LandoltOrientation>[_c(tester).orientation];
    for (var i = 0; i < 12; i++) {
      h.monitor.status = DistanceStatus.tooClose;
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      h.monitor.status = DistanceStatus.ok;
      await _ready(tester);
      seen.add(_c(tester).orientation);
    }
    final q = OrientationSequence(Random(3))..next(); // práctica
    expect(seen, [for (var i = 0; i < 13; i++) q.next()]);
    expect(find.textContaining('Figura 1 de 5'), findsOneWidget);
  });

  for (final s in [DistanceStatus.tooClose, DistanceStatus.tooFar]) {
    testWidgets('ignora respuestas en $s, salvo en demo', (tester) async {
      for (final demo in [false, true]) {
        await tester.pumpWidget(const SizedBox());
        final h = await _pump(tester, demo: demo);
        await _toTest(tester);
        h.monitor.status = s;
        await _tap(tester, correct: true);
        await tester.tap(find.text('No la distingo'));
        await tester.pump(AcuityScreen.gap);
        expect(
          find.textContaining(demo ? 'Figura 3 de 5' : 'Figura 1 de 5'),
          findsOneWidget,
        );
      }
    });
  }

  testWidgets('starting sostenido 2 s pausa y marca faceLost', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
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
    await _line(tester, 0);
    expect(h.results.single.faceLost, isTrue);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('starting breve no pausa ni marca faceLost', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    h.monitor.status = DistanceStatus.starting;
    await tester.pump(const Duration(milliseconds: 1999));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump(const Duration(seconds: 3));
    await _line(tester, 0);
    expect(h.results.single.faceLost, isFalse);
  });

  testWidgets('alternar error e inicio no evita la pausa', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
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
      await _toTest(tester);
      await _tap(tester, correct: true);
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
      expect(find.textContaining('Figura 2 de 5'), findsOneWidget);
      await _line(tester, 0, of: 4);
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
    await _pump(tester);
    await _toTest(tester);
    await tester.tap(find.text('No la distingo'));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    _expectCover();
  });

  testWidgets('toque doble: 300 ms en blanco y sin entrada', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    final pad = _key(LandoltOrientation.up);
    await tester.tap(pad);
    await tester.tap(pad);
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
    await tester.tap(pad, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 299));
    expect(find.byType(LandoltC), findsNothing);
    await tester.tap(pad, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(LandoltC), findsOneWidget);
    expect(find.textContaining('Figura 2 de 5'), findsOneWidget);
    // Desmontar durante el blanco no deja temporizadores.
    await tester.tap(pad);
    await tester.pumpWidget(const SizedBox());
    expect(h.results, isEmpty);
  });

  testWidgets('fuera de rango breve o alterno', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(milliseconds: 500));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump(const Duration(milliseconds: 500));
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LandoltC), findsOneWidget);
    // De lejos a cerca sigue siendo fuera de rango.
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
  });

  testWidgets('ya fuera de rango al empezar', (tester) async {
    final h = await _pump(tester);
    h.monitor.status = DistanceStatus.tooFar;
    await _toTest(tester);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
  });

  for (final s in [DistanceStatus.noFace, DistanceStatus.faceTurned]) {
    testWidgets('$s no pausa y marca faceLost', (tester) async {
      final h = await _pump(tester);
      await _toTest(tester);
      h.monitor.status = s;
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(LandoltC), findsOneWidget);
      await _line(tester, 0);
      expect(h.results.single.faceLost, isTrue);
      expect(h.results.single.distancePauses, 0);
    });
  }

  testWidgets('perder el rostro antes de la prueba no cuenta', (tester) async {
    final h = await _pump(tester);
    h.monitor.status = DistanceStatus.noFace;
    h.monitor.status = DistanceStatus.ok;
    await _toTest(tester);
    await _line(tester, 0);
    expect(h.results.single.faceLost, isFalse);
  });

  testWidgets('acercarse y volver antes de pausar cambia la figura', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _toTest(tester);
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 500));
    h.monitor.status = DistanceStatus.ok;
    await tester.pump();
    // La figura vista de cerca desaparece y se sortea otra.
    expect(find.byType(LandoltC), findsNothing);
    await tester.pump(AcuityScreen.gap);
    expect(find.byType(LandoltC), findsOneWidget);
    expect(find.textContaining('Figura 1 de 5'), findsOneWidget);
    await _line(tester, 0);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('acercarse hasta perder el rostro pausa', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    h.monitor.status = DistanceStatus.tooClose;
    await tester.pump(const Duration(milliseconds: 400));
    h.monitor.status = DistanceStatus.noFace;
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byType(LandoltC), findsNothing);
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('en demo no pausa', (tester) async {
    final h = await _pump(tester, demo: true);
    await _toTest(tester);
    for (final s in DistanceStatus.values) {
      h.monitor.status = s;
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(LandoltC), findsOneWidget, reason: '$s');
    }
    await _line(tester, 0);
    expect(h.results.single.distancePauses, 0);
  });

  testWidgets('salir, y desmontar con temporizador activo', (tester) async {
    final h = await _pump(tester);
    await _toTest(tester);
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    expect(h.exits, 1);
    h.monitor.status = DistanceStatus.tooFar;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    h.monitor.status = DistanceStatus.ok;
    expect(tester.takeException(), isNull);
  });
}
