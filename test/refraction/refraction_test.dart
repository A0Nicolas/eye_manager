import 'dart:ui' as ui;

import 'package:eye_manager/core/distance.dart';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/acuity/presentation/landolt_c.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:eye_manager/features/refraction/presentation/refraction_screen.dart';
import 'package:eye_manager/features/refraction/presentation/stimuli.dart';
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

Future<List<RefractionResult>> _pump(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  bool demo = false,
  _FakeMonitor? monitor,
}) async {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final results = <RefractionResult>[];
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: buildAppTheme(),
      home: RefractionScreen(
        eye: Eye.left,
        monitor: monitor ?? _FakeMonitor(),
        demo: demo,
        distanceCheck: (ready) => Scaffold(
          body: TextButton(onPressed: ready, child: const Text('LISTO')),
        ),
        onDone: results.add,
        onExit: () {},
      ),
    ),
  );
  return results;
}

Future<void> _tap(WidgetTester tester, String text) async {
  expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
  await tester.tap(find.text(text));
  await tester.pump();
  // Bloqueo contra el toque doble.
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
}

Future<void> _toDial(WidgetTester tester) async {
  await _tap(tester, 'LISTO');
  await _tap(tester, 'Ver las líneas');
}

void _expectInside(WidgetTester tester, Finder f) {
  final body = tester.getRect(
    find.ancestor(of: f, matching: find.byType(ClipRect)).first,
  );
  final r = tester.getRect(f);
  expect(body.inflate(0.01).contains(r.topLeft), isTrue, reason: '$r $body');
  expect(body.inflate(0.01).contains(r.bottomRight), isTrue, reason: '$r');
}

void main() {
  testWidgets('un toque doble no responde la pantalla siguiente', (
    tester,
  ) async {
    await _pump(tester);
    await _tap(tester, 'LISTO');
    await tester.tap(find.text('Ver las líneas'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Todas iguales'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Todas iguales'), findsOneWidget);
    await tester.tap(find.text('6-12'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Ver los anillos'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ver los anillos'), findsOneWidget);
  });

  test('rótulos del dial', () {
    expect(dialHours.map(dialLineLabel), [
      '1-7',
      '2-8',
      '3-9',
      '4-10',
      '5-11',
      '6-12',
    ]);
  });

  test('rojo y verde puros de luminancia parecida', () {
    expect(
      duochromeRed.computeLuminance(),
      closeTo(duochromeGreen.computeLuminance(), 0.002),
    );
    expect((duochromeRed.g, duochromeRed.b), (0, 0));
    expect((duochromeGreen.r, duochromeGreen.b), (0, 0));
  });

  for (final (hour, label) in [
    (null, 'Todas iguales'),
    for (final h in dialHours) (h, dialLineLabel(h)),
  ]) {
    for (final (answer, text) in [
      (DuochromeAnswer.red, 'Lado rojo'),
      (DuochromeAnswer.green, 'Lado verde'),
      (DuochromeAnswer.equal, 'Iguales'),
    ]) {
      testWidgets('$label y $text', (tester) async {
        final results = await _pump(tester);
        await _toDial(tester);
        await _tap(tester, label);
        await _tap(tester, 'Ver los anillos');
        expect(results, isEmpty);
        await _tap(tester, text);
        final r = results.single;
        expect((r.eye, r.dialClockHour, r.duochrome), (Eye.left, hour, answer));
      });
    }
  }

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    testWidgets('sin desbordes y estímulo inmune a la letra $size', (
      tester,
    ) async {
      final dials = <Size>{}, panels = <Size>{}, cs = <String>{};
      for (final scale in [1.0, 1.5, 2.0]) {
        await _pump(tester, size: size, scale: scale);
        await _tap(tester, 'LISTO');
        await _tap(tester, 'Ver las líneas');
        final dial = find.byType(AstigmaticDial);
        _expectInside(tester, dial);
        dials.add(tester.getSize(dial));
        for (final l in ['Todas iguales', ...dialHours.map(dialLineLabel)]) {
          expect(find.text(l).hitTestable(), findsOneWidget, reason: l);
        }
        await _tap(tester, '6-12');
        await _tap(tester, 'Ver los anillos');
        final panel = find.byType(DuochromePanel);
        _expectInside(tester, panel);
        panels.add(tester.getSize(panel));
        cs.add(
          [
            for (var i = 0; i < 16; i++)
              tester
                  .getRect(find.byType(LandoltC).at(i))
                  .width
                  .toStringAsFixed(3),
          ].join(' '),
        );
        for (final l in ['Lado rojo', 'Lado verde', 'Iguales']) {
          expect(find.text(l).hitTestable(), findsOneWidget, reason: l);
        }
        // Los rótulos coinciden con la posición de cada botón.
        final mid = size.width / 2;
        expect(tester.getCenter(find.text('Lado rojo')).dx, lessThan(mid));
        expect(tester.getCenter(find.text('Lado verde')).dx, greaterThan(mid));
        expect(
          tester.getCenter(find.text('Izquierda: rojo')).dx,
          lessThan(mid),
        );
        expect(
          tester.getCenter(find.text('Derecha: verde')).dx,
          greaterThan(mid),
        );
        expect(tester.takeException(), isNull);
      }
      expect(dials, hasLength(1), reason: '$dials');
      expect(panels, hasLength(1), reason: '$panels');
      expect(cs, hasLength(1), reason: '$cs');
    });
  }

  /// Deja a la vista el dial o la duocromática.
  Future<void> toStage(WidgetTester tester, bool duo) async {
    await _toDial(tester);
    if (!duo) return;
    await _tap(tester, '3-9');
    await _tap(tester, 'Ver los anillos');
  }

  void background(WidgetTester tester) {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  for (final duo in [false, true]) {
    final stimulus = duo
        ? find.byType(DuochromePanel)
        : find.byType(AstigmaticDial);
    for (final (status, ms) in [
      (DistanceStatus.tooClose, 800),
      (DistanceStatus.tooFar, 800),
      (DistanceStatus.error, 800),
      (DistanceStatus.noPermission, 800),
      (DistanceStatus.starting, 2000),
      (null, 0),
    ]) {
      testWidgets('pausa ${status ?? 'segundo plano'}, duo $duo', (
        tester,
      ) async {
        final m = _FakeMonitor();
        final results = await _pump(tester, monitor: m);
        await toStage(tester, duo);
        if (status == null) {
          background(tester);
        } else {
          m.status = status;
          await tester.pump(Duration(milliseconds: ms - 1));
          expect(stimulus, findsOneWidget);
          await tester.pump(const Duration(milliseconds: 1));
        }
        await tester.pump();
        expect(stimulus, findsNothing);
        expect(find.byType(DistanceMeter), findsOneWidget);
        m.status = DistanceStatus.noFace;
        await tester.pump(const Duration(seconds: 3));
        await _tap(tester, 'Continuar');
        expect(stimulus, findsNothing);
        m.status = DistanceStatus.ok;
        await _tap(tester, 'LISTO');
        expect(stimulus, findsOneWidget);
        if (!duo) {
          await _tap(tester, '3-9');
          await _tap(tester, 'Ver los anillos');
        }
        await _tap(tester, 'Lado verde');
        expect(results.single.dialClockHour, 3);
        expect(results.single.duochrome, DuochromeAnswer.green);
      });
    }

    testWidgets('breve, sin rostro y respuestas fuera de rango, duo $duo', (
      tester,
    ) async {
      final m = _FakeMonitor();
      await _pump(tester, monitor: m);
      await toStage(tester, duo);
      m.status = DistanceStatus.tooFar;
      await tester.pump(const Duration(milliseconds: 400));
      await _tap(tester, duo ? 'Iguales' : 'Todas iguales');
      expect(stimulus, findsOneWidget);
      m.status = DistanceStatus.ok;
      await tester.pump();
      for (final s in [DistanceStatus.noFace, DistanceStatus.faceTurned]) {
        m.status = s;
        await tester.pump(const Duration(seconds: 3));
        expect(stimulus, findsOneWidget);
      }
      await _tap(tester, duo ? 'Iguales' : 'Todas iguales');
      expect(stimulus, findsNothing);
    });

    testWidgets('acercarse hasta perder el rostro pausa, duo $duo', (
      tester,
    ) async {
      final m = _FakeMonitor();
      await _pump(tester, monitor: m);
      await toStage(tester, duo);
      m.status = DistanceStatus.tooClose;
      await tester.pump(const Duration(milliseconds: 400));
      m.status = DistanceStatus.noFace;
      await _tap(tester, duo ? 'Iguales' : 'Todas iguales');
      expect(stimulus, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(stimulus, findsNothing);
      expect(find.text('Continuar'), findsOneWidget);
    });

    testWidgets('demo solo pausa en segundo plano, duo $duo', (tester) async {
      final m = _FakeMonitor();
      await _pump(tester, monitor: m, demo: true);
      await toStage(tester, duo);
      for (final s in DistanceStatus.values) {
        m.status = s;
        await tester.pump(const Duration(seconds: 3));
        expect(stimulus, findsOneWidget, reason: '$s');
      }
      background(tester);
      await tester.pump();
      expect(stimulus, findsNothing);
      await _tap(tester, 'Continuar');
      await _tap(tester, 'LISTO');
      expect(stimulus, findsOneWidget);
    });
  }

  testWidgets('en las instrucciones no pausa; al mostrar el estímulo, sí', (
    tester,
  ) async {
    final m = _FakeMonitor();
    await _pump(tester, monitor: m);
    await _tap(tester, 'LISTO');
    m.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(seconds: 3));
    await _tap(tester, 'Ver las líneas');
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump();
    expect(find.text('Continuar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    m.status = DistanceStatus.ok;
  });

  testWidgets('desmontar con un temporizador activo', (tester) async {
    final m = _FakeMonitor();
    await _pump(tester, monitor: m);
    await _toDial(tester);
    m.status = DistanceStatus.error;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    m.status = DistanceStatus.ok;
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      for (final demo in [false, true]) {
        testWidgets('tapa sin desbordes $size x$scale demo $demo', (
          tester,
        ) async {
          await _pump(tester, size: size, scale: scale, demo: demo);
          await _toDial(tester);
          background(tester);
          await tester.pump();
          expect(tester.takeException(), isNull);
          await _tap(tester, 'Continuar');
        });
      }
    }
  }

  testWidgets('dial centrado en un píxel: vertical = horizontal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.875;
    addTearDown(tester.view.reset);
    for (final d in const [Offset(0, 0), Offset(3.1, 7.4), Offset(5.3, 2.2)]) {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: AppColors.testWhite,
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.only(left: d.dx, top: d.dy),
                  child: const SizedBox.square(
                    dimension: 200,
                    child: AstigmaticDial(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      late ui.Image image;
      final data = (await tester.runAsync(() async {
        image = await box.toImage(pixelRatio: 1.875);
        return image.toByteData();
      }))!;
      int lum(int x, int y) => data.getUint8((y * image.width + x) * 4);
      final c = tester.getCenter(find.byType(AstigmaticDial)) * 1.875;
      final cx = (c.dx - 0.5).round(), cy = (c.dy - 0.5).round();
      for (var k = -6; k <= 6; k++) {
        final profile = [
          lum(cx + k, cy - 60),
          lum(cx + k, cy + 60),
          lum(cx - 60, cy + k),
          lum(cx + 60, cy + k),
        ];
        for (final v in profile) {
          expect(v, closeTo(profile.first, 3), reason: '$d $k $profile');
        }
        if (k.abs() <= 1) expect(profile.first, lessThan(10));
        if (k.abs() >= 3) expect(profile.first, 255);
      }
      image.dispose();
    }
  });

  testWidgets('las dos mitades tienen los mismos anillos y alturas', (
    tester,
  ) async {
    await _pump(tester);
    await _toDial(tester);
    await _tap(tester, 'Todas iguales');
    await _tap(tester, 'Ver los anillos');
    final all = find.byType(LandoltC);
    expect(all, findsNWidgets(16));
    for (var i = 0; i < 8; i++) {
      final a = tester.widget<LandoltC>(all.at(i));
      final b = tester.widget<LandoltC>(all.at(i + 8));
      expect((a.diameterPx, a.orientation), (b.diameterPx, b.orientation));
      expect(
        tester.getSize(all.at(i)).width * 1.875,
        closeTo(a.diameterPx, 1e-6),
      );
      expect(
        tester.getCenter(all.at(i)).dy,
        closeTo(tester.getCenter(all.at(i + 8)).dy, 1e-6),
      );
    }
  });
}
