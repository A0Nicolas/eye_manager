import 'dart:math';
import 'dart:typed_data';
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

  /// Coherente con el estado: fuera de rango queda más allá de ±25 % (la
  /// pantalla vigila en modo monocular).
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

const _seed = 5;

/// Rotaciones y lados del rojo que usará la pantalla con [_seed].
({List<int> rotations, List<bool> redLeft}) _plan() {
  final r = Random(_seed);
  return (rotations: dialOrder(r), redLeft: duoRedOnLeft(r));
}

Future<List<RefractionResult>> _pump(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  bool demo = false,
  bool checkFirst = true,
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
        checkFirst: checkFirst,
        random: Random(_seed),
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
  // Bloqueo contra el toque doble y blanco entre presentaciones.
  await tester.pump(const Duration(milliseconds: 300));
  expect(tester.takeException(), isNull);
}

Future<void> _toDial(WidgetTester tester) async {
  await _tap(tester, 'LISTO');
  await _tap(tester, 'Ver las líneas');
}

/// Responde los 3 diales con [labels] y pasa a la duocromática.
Future<void> _dials(WidgetTester tester, List<String> labels) async {
  for (final l in labels) {
    await _tap(tester, l);
  }
  await _tap(tester, 'Ver los anillos');
}

void _expectInside(WidgetTester tester, Finder f) {
  final body = tester.getRect(
    find.ancestor(of: f, matching: find.byType(ClipRect)).first,
  );
  final r = tester.getRect(f);
  expect(body.inflate(0.01).contains(r.topLeft), isTrue, reason: '$r $body');
  expect(body.inflate(0.01).contains(r.bottomRight), isTrue, reason: '$r');
}

String _header(String text) => 'Ojo izquierdo. $text';

void main() {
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

  testWidgets('recorrido completo: respuestas crudas y análisis', (
    tester,
  ) async {
    final plan = _plan();
    final results = await _pump(tester);
    await _toDial(tester);
    for (var i = 0; i < 3; i++) {
      expect(
        find.text(_header('Dial ${i + 1} de 3. ¿Qué línea ves más nítida?')),
        findsOneWidget,
      );
      expect(
        tester.widget<AstigmaticDial>(find.byType(AstigmaticDial)).rotationDeg,
        plan.rotations[i],
      );
      await _tap(tester, i == 2 ? 'Todas iguales' : '3-9');
    }
    await _tap(tester, 'Ver los anillos');
    final answers = [
      ('Lado rojo', DuochromeAnswer.red),
      ('Lado rojo', DuochromeAnswer.red),
      ('Iguales', DuochromeAnswer.equal),
      ('Lado rojo', DuochromeAnswer.red),
    ];
    for (var i = 0; i < 4; i++) {
      expect(results, isEmpty);
      expect(
        tester.widget<DuochromePanel>(find.byType(DuochromePanel)).redOnLeft,
        plan.redLeft[i],
      );
      expect(find.textContaining('Rojo y verde ${i + 1} de 4'), findsOneWidget);
      await _tap(tester, answers[i].$1);
    }
    final r = results.single;
    expect(r.eye, Eye.left);
    expect(r.dialMeridians, [
      dialMeridianDeg(3, plan.rotations[0]),
      dialMeridianDeg(3, plan.rotations[1]),
      null,
    ]);
    expect(r.duochromeAnswers, [for (final a in answers) a.$2]);
    expect(r.duochrome, DuochromeAnswer.red);
    expect(r.duoConsistency, 3);
    // El análisis es el del dominio sobre las respuestas crudas.
    final a = analyzeDial(r.dialMeridians);
    expect((r.axisDeg, r.dialConsistency), (a.axisDeg, a.consistency));
  });

  testWidgets('los lados del rojo se alternan y los botones los siguen', (
    tester,
  ) async {
    final plan = _plan();
    await _pump(tester);
    await _toDial(tester);
    await _dials(tester, ['1-7', '1-7', '1-7']);
    for (var i = 0; i < 4; i++) {
      final mid = 384 / 2;
      final redLeft = plan.redLeft[i];
      expect(redLeft, i.isEven == plan.redLeft.first);
      final redX = tester.getCenter(find.text('Lado rojo')).dx;
      final greenX = tester.getCenter(find.text('Lado verde')).dx;
      expect(redX < mid, redLeft);
      expect(greenX < mid, !redLeft);
      expect(
        tester
                .getCenter(
                  find.text(redLeft ? 'Izquierda: rojo' : 'Derecha: rojo'),
                )
                .dx <
            mid,
        redLeft,
      );
      await _tap(tester, 'Iguales');
    }
  });

  testWidgets('toques dobles: una respuesta por presentación', (tester) async {
    final results = await _pump(tester);
    await _tap(tester, 'LISTO');
    // El segundo toque de «Ver las líneas» no responde el dial.
    await tester.tap(find.text('Ver las líneas'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Todas iguales'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Dial 1 de 3'), findsOneWidget);
    // Doble toque en el dial: cuenta una vez y en blanco no hay dial.
    await tester.tap(find.text('6-12'));
    await tester.pump();
    expect(find.byType(AstigmaticDial), findsNothing);
    await tester.tap(find.text('6-12'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AstigmaticDial), findsOneWidget);
    expect(find.textContaining('Dial 2 de 3'), findsOneWidget);
    await _tap(tester, '6-12');
    await tester.tap(find.text('6-12'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Ver los anillos'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ver los anillos'), findsOneWidget);
    await _tap(tester, 'Ver los anillos');
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Iguales'));
      await tester.pump();
      if (i < 3) await tester.tap(find.text('Iguales'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    final r = results.single;
    expect(r.dialMeridians, [
      for (final rot in _plan().rotations) dialMeridianDeg(6, rot),
    ]);
    expect(r.duochromeAnswers, List.filled(4, DuochromeAnswer.equal));
  });

  testWidgets('sin comprobar distancia: empieza por las instrucciones', (
    tester,
  ) async {
    await _pump(tester, checkFirst: false);
    expect(find.text('LISTO'), findsNothing);
    // Un toque que venía de la pantalla anterior no avanza.
    await tester.tap(find.text('Ver las líneas'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ver las líneas'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await _tap(tester, 'Ver las líneas');
    expect(find.byType(AstigmaticDial), findsOneWidget);
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    testWidgets('sin desbordes y estímulo inmune a la letra $size', (
      tester,
    ) async {
      final dials = <Size>{}, panels = <Size>{}, cs = <String>{};
      for (final scale in [1.0, 1.5, 2.0]) {
        await _pump(tester, size: size, scale: scale);
        await _toDial(tester);
        for (var i = 0; i < 3; i++) {
          final dial = find.byType(AstigmaticDial);
          _expectInside(tester, dial);
          dials.add(tester.getSize(dial));
          for (final l in ['Todas iguales', ...dialHours.map(dialLineLabel)]) {
            expect(find.text(l).hitTestable(), findsOneWidget, reason: l);
          }
          await _tap(tester, '6-12');
        }
        await _tap(tester, 'Ver los anillos');
        for (var i = 0; i < 4; i++) {
          final panel = find.byType(DuochromePanel);
          _expectInside(tester, panel);
          panels.add(tester.getSize(panel));
          cs.add(
            [
              for (var k = 0; k < 16; k++)
                tester
                    .getRect(find.byType(LandoltC).at(k))
                    .width
                    .toStringAsFixed(3),
            ].join(' '),
          );
          for (final l in ['Lado rojo', 'Lado verde', 'Iguales']) {
            expect(find.text(l).hitTestable(), findsOneWidget, reason: l);
          }
          expect(tester.takeException(), isNull);
          await _tap(tester, 'Iguales');
        }
      }
      expect(dials, hasLength(1), reason: '$dials');
      expect(panels, hasLength(1), reason: '$panels');
      expect(cs, hasLength(1), reason: '$cs');
    });
  }

  /// Deja a la vista el segundo dial o la segunda duocromática.
  Future<void> toStage(WidgetTester tester, bool duo) async {
    await _toDial(tester);
    await _tap(tester, '3-9');
    if (!duo) return;
    await _dials(tester, ['3-9', '3-9']);
    await _tap(tester, 'Lado verde');
  }

  /// Termina desde el segundo dial o la segunda duocromática.
  Future<void> finish(WidgetTester tester, bool duo) async {
    if (!duo) await _dials(tester, ['3-9', '3-9']);
    for (var i = duo ? 1 : 0; i < 4; i++) {
      await _tap(tester, 'Lado verde');
    }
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
    final counter = duo ? 'Rojo y verde 2 de 4' : 'Dial 2 de 3';
    for (final (status, ms) in [
      // Con un ojo tapado, fuera de rango pausa a los 3 s.
      (DistanceStatus.tooClose, 3000),
      (DistanceStatus.tooFar, 3000),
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
        // Vuelve a la misma presentación, sin registrar nada en la pausa.
        expect(stimulus, findsOneWidget);
        expect(find.textContaining(counter), findsOneWidget);
        await finish(tester, duo);
        final r = results.single;
        expect(r.dialMeridians, hasLength(3));
        // 3-9 girado 0, 10 y 20° da 180, 170 y 160: los extremos distan 20°.
        expect(r.dialConsistency, 2);
        expect(r.axisDeg, isNotNull);
        expect(r.duochrome, DuochromeAnswer.green);
        expect(r.duochromeAnswers, hasLength(4));
      });
    }

    testWidgets('breve, sin rostro y respuestas fuera de rango, duo $duo', (
      tester,
    ) async {
      final m = _FakeMonitor();
      await _pump(tester, monitor: m);
      await toStage(tester, duo);
      final answer = duo ? 'Iguales' : 'Todas iguales';
      m.status = DistanceStatus.tooFar;
      await tester.pump(const Duration(milliseconds: 400));
      await _tap(tester, answer);
      expect(find.textContaining(counter), findsOneWidget);
      m.status = DistanceStatus.ok;
      await tester.pump();
      for (final s in [DistanceStatus.noFace, DistanceStatus.faceTurned]) {
        m.status = s;
        await tester.pump(const Duration(seconds: 3));
        expect(stimulus, findsOneWidget);
      }
      await _tap(tester, answer);
      expect(find.textContaining(counter), findsNothing);
    });

    // Hallazgo 5 (06/12/2026): con la mano delante de un ojo ML Kit pierde
    // el rostro; con un ojo tapado eso no pausa.
    testWidgets('ojo tapado: perder el rostro no pausa, duo $duo', (
      tester,
    ) async {
      final m = _FakeMonitor();
      await _pump(tester, monitor: m);
      await toStage(tester, duo);
      m.status = DistanceStatus.tooClose;
      await tester.pump(const Duration(milliseconds: 400));
      m.status = DistanceStatus.noFace;
      await tester.pump(const Duration(seconds: 5));
      expect(stimulus, findsOneWidget);
      expect(find.text('Continuar'), findsNothing);
      await _tap(tester, duo ? 'Iguales' : 'Todas iguales');
      expect(find.textContaining(counter), findsNothing);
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

  testWidgets('pausa durante el blanco entre presentaciones', (tester) async {
    final m = _FakeMonitor();
    final results = await _pump(tester, monitor: m);
    await _toDial(tester);
    await tester.tap(find.text('1-7'));
    await tester.pump();
    background(tester);
    await tester.pump();
    expect(find.text('Continuar'), findsOneWidget);
    await _tap(tester, 'Continuar');
    await _tap(tester, 'LISTO');
    expect(find.byType(AstigmaticDial), findsOneWidget);
    expect(find.textContaining('Dial 2 de 3'), findsOneWidget);
    await _dials(tester, ['1-7', '1-7']);
    for (var i = 0; i < 4; i++) {
      await _tap(tester, 'Iguales');
    }
    expect(results.single.dialMeridians, hasLength(3));
  });

  testWidgets('en las instrucciones no pausa; al mostrar el estímulo, sí', (
    tester,
  ) async {
    final m = _FakeMonitor();
    await _pump(tester, monitor: m);
    await _tap(tester, 'LISTO');
    m.status = DistanceStatus.tooFar;
    await tester.pump(const Duration(seconds: 3));
    await _tap(tester, 'Ver las líneas');
    await tester.pump(const Duration(milliseconds: 3000));
    await tester.pump();
    expect(find.text('Continuar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    m.status = DistanceStatus.ok;
  });

  testWidgets('desmontar con temporizadores activos', (tester) async {
    final m = _FakeMonitor();
    await _pump(tester, monitor: m);
    await _toDial(tester);
    await tester.tap(find.text('1-7'));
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

  Future<ByteData> render(
    WidgetTester tester,
    Widget child,
    void Function(ui.Image) keep,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: ColoredBox(color: AppColors.testWhite, child: child),
        ),
      ),
    );
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 1.875);
      keep(image);
      return image.toByteData();
    }))!;
  }

  testWidgets('dial centrado en un píxel: vertical = horizontal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.875;
    addTearDown(tester.view.reset);
    for (final d in const [Offset(0, 0), Offset(3.1, 7.4), Offset(5.3, 2.2)]) {
      late ui.Image image;
      final data = await render(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.only(left: d.dx, top: d.dy),
            child: const SizedBox.square(
              dimension: 200,
              child: AstigmaticDial(),
            ),
          ),
        ),
        (i) => image = i,
      );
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

  testWidgets('el dial girado dibuja cada línea en su meridiano', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.875;
    addTearDown(tester.view.reset);
    for (final rot in dialRotationsDeg) {
      late ui.Image image;
      final data = await render(
        tester,
        Center(
          child: SizedBox.square(
            dimension: 240,
            child: AstigmaticDial(rotationDeg: rot),
          ),
        ),
        (i) => image = i,
      );
      int lum(Offset p) =>
          data.getUint8((p.dy.round() * image.width + p.dx.round()) * 4);
      final c = tester.getCenter(find.byType(AstigmaticDial)) * 1.875;
      for (final h in dialHours) {
        // Meridiano clínico: 0° a la derecha, antihorario (y hacia arriba).
        final a = dialMeridianDeg(h, rot) * pi / 180;
        final dir = Offset(cos(a), -sin(a));
        expect(lum(c + dir * 120), lessThan(60), reason: 'rot $rot hora $h');
        expect(lum(c - dir * 120), lessThan(60), reason: 'rot $rot hora $h');
        // A 15° de la línea no hay tinta.
        final b = a + 15 * pi / 180;
        expect(lum(c + Offset(cos(b), -sin(b)) * 120), 255);
      }
      image.dispose();
    }
  });

  testWidgets('las dos mitades tienen los mismos anillos y alturas', (
    tester,
  ) async {
    await _pump(tester);
    await _toDial(tester);
    await _dials(tester, ['1-7', '1-7', '1-7']);
    for (var p = 0; p < 2; p++) {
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
      await _tap(tester, 'Iguales');
    }
  });
}
