import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/color_vision/domain/cct.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:eye_manager/features/color_vision/presentation/cct_view.dart';
import 'package:eye_manager/features/color_vision/presentation/color_inputs.dart';
import 'package:eye_manager/features/color_vision/presentation/color_test_screen.dart';
import 'package:eye_manager/features/color_vision/presentation/plate_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _frame = Duration(milliseconds: 16);
final _plate = find.byType(PlateView);
final _cct = find.byType(CctView);
final _results = <ColorResult>[];
var _exits = 0;

const _plates = ColorProtocol.scoredPlates;

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  int seed = 1,
  double? dpi,
}) async {
  _results.clear();
  _exits = 0;
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final zero = tester.binding.clock.now();
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: buildAppTheme(),
      home: ColorTestScreen(
        random: math.Random(seed),
        dpi: dpi,
        now: () => tester.binding.clock.now().difference(zero),
        onDone: _results.add,
        onExit: () => _exits++,
      ),
    ),
  );
  await tester.pump();
}

PlateSpec _spec(WidgetTester tester) =>
    tester.widget<PlateView>(_plate).plate.spec;

bool _accepting(WidgetTester tester) =>
    tester.widget<PlateKeypad>(find.byType(PlateKeypad)).enabled;

/// Avanza el blanco hasta que se aceptan respuestas.
Future<void> _show(WidgetTester tester, [Finder? stimulus]) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
  await tester.pump(plateGap);
  expect(stimulus ?? _plate, findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump();
}

Future<void> _press(WidgetTester tester, String label) =>
    _tap(tester, find.text(label).last);

Future<void> _digit(WidgetTester tester, int d) =>
    _tap(tester, find.byKey(PlateKeypad.digitKey(d)));

/// Escribe [number]; null = «No veo número». Si escribe menos cifras de las
/// que tiene la lámina, toca «Listo».
Future<void> _type(WidgetTester tester, int? number) async {
  if (number == null) return _tap(tester, find.byKey(PlateKeypad.noneKey));
  final slots = _spec(tester).slots;
  final digits = '$number'.split('').map(int.parse).toList();
  for (final d in digits) {
    await _digit(tester, d);
  }
  if (digits.length < slots) {
    await _tap(tester, find.byKey(PlateKeypad.doneKey));
  }
}

Future<void> _toPlates(WidgetTester tester) async {
  expect(find.text('Visión del color: láminas'), findsOneWidget);
  await _press(tester, 'Ver la demostración');
  await _show(tester);
  expect(_spec(tester).kind, PlateKind.demo);
  await _type(tester, _spec(tester).number);
  await _press(tester, 'Comenzar las láminas');
}

/// Responde todas las láminas con [answer].
Future<void> _answerPlates(
  WidgetTester tester,
  int? Function(PlateSpec) answer, {
  int count = _plates,
}) async {
  for (var i = 0; i < count; i++) {
    await _show(tester);
    await _type(tester, answer(_spec(tester)));
  }
}

/// Eje, nivel (× 10⁻⁴) y abertura del estímulo de la C, leídos de los puntos.
(ConfusionAxis, int, CctGap) _readCct(WidgetTester tester) {
  final dots = tester.widget<CctView>(_cct).dots;
  Uv meanUv(bool inC) {
    var (u, v, n) = (0.0, 0.0, 0);
    for (final d in dots.where((d) => d.inC == inC)) {
      final (du, dv) = linearToUv(argbToLinear(d.argb));
      u += du;
      v += dv;
      n++;
    }
    return (u / n, v / n);
  }

  final c = meanUv(true), b = meanUv(false);
  final d = (c.$1 - b.$1, c.$2 - b.$2);
  final axis = ConfusionAxis.values.reduce((x, y) {
    double dot(ConfusionAxis a) =>
        d.$1 * a.direction.$1 + d.$2 * a.direction.$2;
    return dot(x) >= dot(y) ? x : y;
  });
  var (mx, my) = (0.0, 0.0);
  final inC = dots.where((d) => d.inC).toList();
  for (final p in inC) {
    mx += p.x / inC.length;
    my += p.y / inC.length;
  }
  // La C pesa hacia el lado opuesto a la abertura.
  final gap = mx.abs() > my.abs()
      ? (mx > 0 ? CctGap.left : CctGap.right)
      : (my > 0 ? CctGap.up : CctGap.down);
  return (axis, (uvDistance(c, b) * 1e4).round(), gap);
}

/// Hace la prueba de la C: ve la abertura si el nivel alcanza su umbral en
/// ese eje; si no, toca «No la veo».
Future<int> _doCct(
  WidgetTester tester,
  Map<ConfusionAxis, int> thresholds,
) async {
  expect(find.text('Visión del color: anillos'), findsOneWidget);
  await _press(tester, 'Comenzar los anillos');
  var trials = 0;
  while (_results.isEmpty) {
    await _show(tester, _cct);
    final (axis, level, gap) = _readCct(tester);
    final sees = level >= thresholds[axis]!;
    await _tap(
      tester,
      find.byKey(sees ? ValueKey(gap) : const ValueKey(GapPad.noneLabel)),
    );
    expect(++trials, lessThan(200));
  }
  return trials;
}

const _normal = {
  ConfusionAxis.protan: 60,
  ConfusionAxis.deutan: 60,
  ConfusionAxis.tritan: 80,
};
const _blind = {
  ConfusionAxis.protan: 1 << 20,
  ConfusionAxis.deutan: 1 << 20,
  ConfusionAxis.tritan: 1 << 20,
};

void _lifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

const _toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _toForeground = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  testWidgets('recorrido completo con visión normal', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerPlates(tester, (s) => s.normalAnswer);
    final trials = await _doCct(tester, _normal);
    final r = _results.single;
    // ignore: avoid_print
    print(
      'ensayos de la C: $trials; umbrales ${r.cct!.protan} '
      '${r.cct!.deutan} ${r.cct!.tritan}',
    );
    expect(r.outcome, ColorOutcome.normal);
    expect(r.correct, 16);
    expect(r.total, 16);
    expect(r.timeouts, 0);
    expect(r.type, isNull);
    expect(r.severity, isNull);
    expect(r.plateScores[ColorPlateGroup.tritan], (correct: 2, total: 2));
    expect(r.cct!.protan, inInclusiveRange(40, 90));
    expect(r.cct!.tritan, inInclusiveRange(55, 120));
    // 18 láminas a ~3,5 s y ensayos de la C a ~2,5 s: ≤ 6 min.
    expect(_plates * 3.5 + trials * 2.5, lessThan(360));
  });

  testWidgets('recorrido de un protán: sospecha, tipo y severidad', (
    tester,
  ) async {
    await _open(tester, seed: 2);
    await _toPlates(tester);
    await _answerPlates(
      tester,
      (s) => switch (s.kind) {
        PlateKind.transformation => s.altNumber,
        PlateKind.vanishing => null,
        PlateKind.hidden => s.number,
        // Solo la cifra que conserva: se escribe una y se toca «Listo».
        PlateKind.classification => s.deutanLostDigit,
        _ => s.normalAnswer,
      },
    );
    await _doCct(tester, {..._normal, ConfusionAxis.protan: 1 << 20});
    final r = _results.single;
    expect(r.outcome, ColorOutcome.redGreenSuspect);
    expect(r.type, ColorType.protan);
    expect(r.cctType, ColorType.protan);
    expect(r.severity, ColorSeverity.strong);
    expect(r.correct, 0);
    expect(r.plateScores[ColorPlateGroup.classification]!.correct, 0);
  });

  testWidgets('nada visible: todo al tope y sospecha fuerte', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerPlates(tester, (_) => null);
    final trials = await _doCct(tester, _blind);
    final r = _results.single;
    expect(trials, lessThan(40));
    expect(r.outcome, isNot(ColorOutcome.normal));
    expect(r.cct!.protan, CctProtocol.ceilingOf(ConfusionAxis.protan));
    expect(r.plateScores[ColorPlateGroup.hidden]!.correct, 2);
  });

  testWidgets('casillas: 2 cifras se envían solas; 1 cifra con «Listo»', (
    tester,
  ) async {
    await _open(tester);
    await _press(tester, 'Ver la demostración');
    await _show(tester);
    expect(_spec(tester).slots, 2);
    EntrySlots slots() => tester.widget(find.byType(EntrySlots));
    expect(slots().slots, 2);
    expect(
      tester.widget<ColorKey>(find.byKey(PlateKeypad.doneKey)).onTap,
      isNull,
    );
    await _digit(tester, 4);
    expect(slots().digits, [4]);
    expect(_plate, findsOneWidget);
    expect(
      tester.widget<ColorKey>(find.byKey(PlateKeypad.doneKey)).onTap,
      isNotNull,
    );
    await _digit(tester, 7);
    expect(_plate, findsNothing);
    expect(find.text('Demostración terminada'), findsOneWidget);
    await _press(tester, 'Comenzar las láminas');
    // Una lámina de 1 cifra se envía con la primera.
    var guard = 0;
    while (true) {
      await _show(tester);
      if (_spec(tester).slots == 1) break;
      await _type(tester, null);
      expect(++guard, lessThan(_plates));
    }
    await _digit(tester, 3);
    expect(_plate, findsNothing);
  });

  testWidgets('el tiempo agotado: sin cifras es timeout; con una, respuesta', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    var partial = 0;
    for (var i = 0; i < _plates; i++) {
      await _show(tester);
      final spec = _spec(tester);
      if (spec.kind == PlateKind.classification) {
        await _digit(tester, spec.deutanLostDigit);
        partial++;
      }
      // 3 s de lámina y luego el margen para escribir.
      await tester.pump(ColorProtocol.timeLimit);
      expect(_plate, findsNothing);
      await tester.pump(ColorProtocol.answerGrace);
    }
    await _doCct(tester, _normal);
    final r = _results.single;
    expect(r.timeouts, _plates - partial);
    expect(partial, 4);
    expect(r.correct, 0);
  });

  testWidgets('el límite es de 3 s exactos desde que se ve la lámina', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    for (var i = 0; i < 3; i++) {
      await tester.pump(_frame);
    }
    await tester.pump(plateGap);
    var frames = 0;
    while (!_accepting(tester)) {
      await tester.pump(_frame);
      expect(++frames, lessThan(5));
    }
    await tester.pump(const Duration(milliseconds: 2980));
    expect(_plate, findsOneWidget);
    expect(_accepting(tester), isTrue);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_plate, findsNothing);
  });

  testWidgets('el anillo sigue al reloj', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _show(tester);
    CountdownRing ring() => tester.widget(find.byType(CountdownRing));
    expect(ring().seconds, 3);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(ring().seconds, 2);
    expect(ring().remaining, closeTo(0.5, 0.03));
  });

  testWidgets('doble toque en «No veo número»: solo cuenta uno', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _show(tester);
    await tester.tap(find.byKey(PlateKeypad.noneKey));
    await tester.tap(find.byKey(PlateKeypad.noneKey));
    await tester.pump();
    expect(_plate, findsNothing);
    expect(_accepting(tester), isFalse);
    await tester.tap(find.byKey(PlateKeypad.noneKey));
    await tester.pump(_frame);
    expect(find.text('Lámina 2 de $_plates'), findsOneWidget);
  });

  testWidgets('demostración: se puede repetir y no puntúa', (tester) async {
    await _open(tester);
    await _press(tester, 'Ver la demostración');
    await _show(tester);
    final first = _spec(tester);
    await _type(tester, null);
    await _press(tester, 'Repetir la demostración');
    await _show(tester);
    expect(_spec(tester).kind, PlateKind.demo);
    expect(_spec(tester).number, isNot(first.number));
    await tester.pump(ColorProtocol.timeLimit + ColorProtocol.answerGrace);
    expect(find.text('Demostración terminada'), findsOneWidget);
    await _press(tester, 'Comenzar las láminas');
    await _answerPlates(tester, (s) => s.normalAnswer);
    await _doCct(tester, _normal);
    expect(_results.single.correct, 16);
    expect(_results.single.timeouts, 0);
  });

  testWidgets('nunca revela si acertó', (tester) async {
    Future<List<String>> texts(bool correct) async {
      await _open(tester);
      await _toPlates(tester);
      await _answerPlates(
        tester,
        (s) => correct ? s.normalAnswer : 99,
        count: 1,
      );
      return [
        for (final t in tester.widgetList<Text>(find.byType(Text)))
          t.data ?? '',
      ];
    }

    expect(await texts(true), await texts(false));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('segundo plano: oculta, pausa y reemplaza la lámina', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerPlates(tester, (s) => s.normalAnswer, count: 2);
    await _show(tester);
    final seen = _spec(tester);
    _lifecycle(tester, _toBackground);
    await tester.pump(const Duration(seconds: 30));
    _lifecycle(tester, _toForeground);
    await tester.pump();
    expect(_plate, findsNothing);
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await _press(tester, 'Continuar');
    expect(find.text('Lámina 3 de $_plates'), findsOneWidget);
    await _show(tester);
    expect(_spec(tester).kind, seen.kind);
    expect(_spec(tester).delta, seen.delta);
    expect(_spec(tester).number, isNot(seen.number));
    expect(_spec(tester).seed, isNot(seen.seed));
    await _type(tester, _spec(tester).normalAnswer);
    await _answerPlates(tester, (s) => s.normalAnswer, count: _plates - 3);
    await _doCct(tester, _normal);
    expect(_results.single.correct, 16);
    expect(_results.single.timeouts, 0);
  });

  testWidgets('segundo plano durante la C: pausa y cambia el estímulo', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerPlates(tester, (s) => s.normalAnswer);
    await _press(tester, 'Comenzar los anillos');
    await _show(tester, _cct);
    final seen = tester.widget<CctView>(_cct).dots;
    _lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(_cct, findsNothing);
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await _press(tester, 'Continuar');
    await _show(tester, _cct);
    expect(tester.widget<CctView>(_cct).dots, isNot(same(seen)));
    expect(_results, isEmpty);
  });

  testWidgets('segundo plano durante el blanco no pierde láminas', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await tester.pump(_frame);
    _lifecycle(tester, _toBackground);
    await tester.pump(const Duration(seconds: 5));
    _lifecycle(tester, _toForeground);
    await tester.pump(const Duration(seconds: 5));
    expect(_plate, findsNothing);
    await _press(tester, 'Continuar');
    expect(find.text('Lámina 1 de $_plates'), findsOneWidget);
  });

  testWidgets('el diálogo de salida también pausa la lámina', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _show(tester);
    showExitDialog(tester.element(find.byType(ColorTestScreen)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(_plate, findsNothing);
    await _press(tester, 'Seguir evaluando');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Prueba en pausa'), findsOneWidget);
  });

  testWidgets('el botón de salir llama a onExit', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _show(tester);
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    await tester.pump(_frame);
    expect(_exits, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('con dpi, la C mide 4,3° a 40 cm', (tester) async {
    await _open(tester, dpi: 400);
    await _toPlates(tester);
    await _answerPlates(tester, (_) => null);
    await _press(tester, 'Comenzar los anillos');
    await _show(tester, _cct);
    final size = tester.getSize(
      find.descendant(of: _cct, matching: find.byType(CustomPaint)),
    );
    final wanted = cctFieldDiameterPx(400) / 1.875;
    expect(size.width, closeTo(wanted, 0.5));
    // El diámetro de la C es 1/1,35 del campo: ≈ 30 mm.
    expect(size.width / cctFieldScale * 1.875 / 400 * 25.4, closeTo(30, 0.2));
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    testWidgets('sin desbordes y estímulos inmunes a la letra en $size', (
      tester,
    ) async {
      final stimuli = <List<Size>>[];
      for (final scale in [1.0, 1.5]) {
        final sizes = <Size>[];
        await _open(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Ver la demostración'));
        await _press(tester, 'Ver la demostración');
        await _show(tester);
        sizes.add(tester.getSize(_plate));
        await _type(tester, null);
        final start = find.text('Comenzar las láminas');
        await tester.ensureVisible(start);
        await _press(tester, 'Comenzar las láminas');
        for (var i = 0; i < _plates; i++) {
          await _show(tester);
          if (i == 0) {
            sizes.add(tester.getSize(_plate));
            for (final key in [
              PlateKeypad.digitKey(1),
              PlateKeypad.digitKey(0),
              PlateKeypad.doneKey,
              PlateKeypad.noneKey,
            ]) {
              expect(
                tester.getRect(find.byKey(key)).bottom,
                lessThanOrEqualTo(size.height),
              );
            }
          }
          await _type(tester, null);
        }
        expect(tester.takeException(), isNull);
        final begin = find.text('Comenzar los anillos');
        await tester.ensureVisible(begin);
        await _press(tester, 'Comenzar los anillos');
        await _show(tester, _cct);
        sizes.add(tester.getSize(_cct));
        for (final key in [
          const ValueKey(CctGap.up),
          const ValueKey(CctGap.down),
          const ValueKey(GapPad.noneLabel),
        ]) {
          expect(
            tester.getRect(find.byKey(key)).bottom,
            lessThanOrEqualTo(size.height),
          );
        }
        _lifecycle(tester, [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump();
        expect(tester.takeException(), isNull);
        stimuli.add(sizes);
      }
      // ignore: avoid_print
      print('$size → estímulos ${stimuli.first}');
      expect(stimuli.first, stimuli.last);
      for (final s in stimuli.first.take(2)) {
        expect(s.shortestSide, greaterThan(180));
      }
    });
  }
}
