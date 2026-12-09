import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_profile.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:eye_manager/features/color_vision/presentation/color_inputs.dart';
import 'package:eye_manager/features/color_vision/presentation/color_test_screen.dart';
import 'package:eye_manager/features/color_vision/presentation/plate_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _frame = Duration(milliseconds: 16);
final _plate = find.byType(PlateView);
final _results = <ColorResult>[];
var _exits = 0;

const _screening = ColorProtocol.screeningPlates;
const _ladder = ColorProtocol.ladderPlates;

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
  int seed = 1,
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
        now: () => tester.binding.clock.now().difference(zero),
        onDone: _results.add,
        onExit: () => _exits++,
      ),
    ),
  );
  await tester.pump();
}

/// Lámina a la vista (en la escalera, la de la pantalla, no el ejemplo).
PlateSpec _spec(WidgetTester tester) =>
    tester.widget<PlateView>(_plate.last).plate.spec;

bool _accepting(WidgetTester tester) {
  final pad = find.byType(QuadrantPad);
  if (pad.evaluate().isNotEmpty) {
    return tester.widget<QuadrantPad>(pad).enabled;
  }
  return tester.widget<PlateKeypad>(find.byType(PlateKeypad)).enabled;
}

/// Avanza el blanco hasta que se aceptan respuestas.
Future<void> _show(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
  await tester.pump(plateGap);
  expect(_plate, findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pump();
}

Future<void> _press(WidgetTester tester, String label) async {
  final f = find.text(label).last;
  await tester.ensureVisible(f);
  await _tap(tester, f);
}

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

/// Marca [quadrants] y toca «Listo»; vacío = «No veo ninguna».
Future<void> _mark(WidgetTester tester, Set<int> quadrants) async {
  if (quadrants.isEmpty) {
    return _tap(tester, find.byKey(QuadrantPad.noneKey));
  }
  for (final q in quadrants) {
    await _tap(tester, find.byKey(QuadrantPad.quadrantKey(q)));
  }
  await _tap(tester, find.byKey(QuadrantPad.doneKey));
}

Future<void> _toPlates(WidgetTester tester) async {
  expect(find.text('Visión del color: números'), findsOneWidget);
  await _press(tester, 'Hacer la práctica');
  await _show(tester);
  expect(_spec(tester).kind, PlateKind.demo);
  await _type(tester, _spec(tester).number);
  await _press(tester, 'Empezar las láminas');
}

Future<void> _answerScreening(
  WidgetTester tester,
  int? Function(PlateSpec) answer, {
  int count = _screening,
}) async {
  for (var i = 0; i < count; i++) {
    await _show(tester);
    await _type(tester, answer(_spec(tester)));
  }
}

/// Instrucciones y práctica de la escalera.
Future<void> _toLadder(WidgetTester tester) async {
  expect(find.text('Visión del color: figuras'), findsOneWidget);
  await _press(tester, 'Hacer la práctica');
  await _show(tester);
  expect(_spec(tester).kind, PlateKind.ladderDemo);
  await _mark(tester, _spec(tester).occupied);
  expect(find.text('¡Muy bien!'), findsOneWidget);
  await _press(tester, 'Empezar las figuras');
}

Future<void> _answerLadder(
  WidgetTester tester,
  Set<int> Function(PlateSpec) answer, {
  int count = _ladder,
}) async {
  for (var i = 0; i < count; i++) {
    await _show(tester);
    await _mark(tester, answer(_spec(tester)));
  }
}

/// Cuadrantes de las figuras que no son de [axes].
Set<int> Function(PlateSpec) _missing(Set<PlateAxis> axes) =>
    (s) => {
      for (final f in s.figures)
        if (!axes.contains(f.axis)) f.quadrant,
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
    await _answerScreening(tester, (s) => s.number);
    await _toLadder(tester);
    await _answerLadder(tester, (s) => s.occupied);
    final r = _results.single;
    expect(r.outcome, ColorOutcome.normal);
    expect((r.correct, r.total), (31, 31));
    expect(r.timeouts, 0);
    expect(r.type, isNull);
    expect(r.severity, isNull);
    expect(r.cct, isNull);
    expect(r.records, hasLength(ColorProtocol.totalPlates));
    expect(r.records.take(_screening).map((x) => x.kind).toSet(), {
      PlateRecordKind.vanishing,
      PlateRecordKind.transformation,
    });
    final p = colorProfileOf(r)!;
    expect(p.type, ColorProfileType.none);
    expect(p.reliable, isTrue);
    expect(r.records.every((x) => x.rtMs > 0), isTrue);
  });

  testWidgets('recorrido con patrón protán: sospecha, tipo y grado', (
    tester,
  ) async {
    await _open(tester, seed: 2);
    await _toPlates(tester);
    await _answerScreening(
      tester,
      (s) => s.kind == PlateKind.transformation ? s.altNumber : null,
    );
    await _toLadder(tester);
    await _answerLadder(tester, _missing({PlateAxis.protan}));
    final r = _results.single;
    expect(r.outcome, ColorOutcome.redGreenSuspect);
    expect(r.type, ColorType.protan);
    expect(r.severity, ColorSeverity.strong);
    final p = colorProfileOf(r)!;
    expect(p.type, ColorProfileType.protan);
    expect(p.confidence, ColorConfidence.high);
    expect(p.alternativeReads, 2);
    expect((p.protanOnlyMisses, p.deutanOnlyMisses), (10, 0));
  });

  testWidgets('cuadrantes: se marcan y desmarcan con icono y texto', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerScreening(tester, (s) => s.number);
    await _press(tester, 'Hacer la práctica');
    await _show(tester);
    ColorKey key(Key k) => tester.widget<ColorKey>(find.byKey(k));
    expect(key(QuadrantPad.doneKey).onTap, isNull);
    expect(
      find.text(QuadrantPad.selectedLabel, findRichText: true),
      findsNothing,
    );
    await _tap(tester, find.byKey(QuadrantPad.quadrantKey(1)));
    expect(key(QuadrantPad.quadrantKey(1)).selected, isTrue);
    expect(key(QuadrantPad.quadrantKey(0)).selected, isFalse);
    expect(find.text('Arriba derecha\n${QuadrantPad.selectedLabel}'), findsOne);
    expect(
      find.descendant(
        of: find.byKey(QuadrantPad.quadrantKey(1)),
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
    expect(key(QuadrantPad.doneKey).onTap, isNotNull);
    expect(
      tester.getSemantics(find.byKey(QuadrantPad.quadrantKey(1))),
      matchesSemantics(
        label: 'Figura arriba derecha',
        isButton: true,
        isEnabled: true,
        hasEnabledState: true,
        isSelected: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    await _tap(tester, find.byKey(QuadrantPad.quadrantKey(1)));
    expect(key(QuadrantPad.quadrantKey(1)).selected, isFalse);
    expect(key(QuadrantPad.doneKey).onTap, isNull);
  });

  testWidgets('tiempo agotado: sin marcas es timeout; con marcas, respuesta', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    for (var i = 0; i < _screening; i++) {
      await _show(tester);
      await tester.pump(ColorProtocol.timeLimit);
      expect(_plate, findsNothing);
      await tester.pump(ColorProtocol.answerGrace);
    }
    await _toLadder(tester);
    var partial = 0;
    for (var i = 0; i < _ladder; i++) {
      await _show(tester);
      final spec = _spec(tester);
      if (spec.figures.isNotEmpty && i.isEven) {
        await _tap(
          tester,
          find.byKey(QuadrantPad.quadrantKey(spec.figures.first.quadrant)),
        );
        partial++;
      }
      // 5 s de lámina y luego el margen para tocar.
      await tester.pump(ColorProtocol.ladderTimeLimit);
      expect(_plate, findsNothing);
      expect(_accepting(tester), isTrue);
      await tester.pump(ColorProtocol.ladderAnswerGrace);
    }
    final r = _results.single;
    expect(r.timeouts, _screening + _ladder - partial);
    final answered = r.records.where((x) => x.tapped.isNotEmpty);
    expect(answered, hasLength(partial));
    expect(answered.every((x) => !x.timedOut && x.tapped.length == 1), isTrue);
  });

  testWidgets('límites exactos: 3 s en los números y 5 s en las figuras', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    Future<void> waitAccepting() async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(_frame);
      }
      await tester.pump(plateGap);
      var frames = 0;
      while (!_accepting(tester)) {
        await tester.pump(_frame);
        expect(++frames, lessThan(5));
      }
    }

    await waitAccepting();
    await tester.pump(const Duration(milliseconds: 2980));
    expect(_plate, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_plate, findsNothing);
    await _type(tester, null);
    await _answerScreening(tester, (s) => s.number, count: _screening - 1);
    await _toLadder(tester);
    await waitAccepting();
    await tester.pump(const Duration(milliseconds: 4980));
    expect(_plate, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_plate, findsNothing);
    await tester.pump(const Duration(milliseconds: 3980));
    expect(_accepting(tester), isTrue);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_accepting(tester), isFalse);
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
    await _type(tester, null);
    await _answerScreening(tester, (s) => s.number, count: _screening - 1);
    await _toLadder(tester);
    await _show(tester);
    expect(ring().seconds, 5);
    await tester.pump(const Duration(milliseconds: 2500));
    expect(ring().remaining, closeTo(0.5, 0.03));
  });

  testWidgets('doble toque en «No veo ninguna»: solo cuenta uno', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerScreening(tester, (s) => s.number);
    await _toLadder(tester);
    await _show(tester);
    await tester.tap(find.byKey(QuadrantPad.noneKey));
    await tester.tap(find.byKey(QuadrantPad.noneKey));
    await tester.pump();
    expect(_plate, findsNothing);
    expect(_accepting(tester), isFalse);
    await tester.pump(_frame);
    expect(find.text('Lámina 2 de $_ladder'), findsOneWidget);
  });

  testWidgets('las prácticas se pueden repetir y no puntúan', (tester) async {
    await _open(tester);
    await _press(tester, 'Hacer la práctica');
    await _show(tester);
    final first = _spec(tester);
    await _type(tester, null);
    expect(find.text('Fíjate en esto'), findsOneWidget);
    expect(find.textContaining('${first.number}'), findsWidgets);
    await _press(tester, 'Repetir la práctica');
    await _show(tester);
    expect(_spec(tester).kind, PlateKind.demo);
    expect(_spec(tester).number, isNot(first.number));
    // La práctica no tiene límite de tiempo.
    await tester.pump(ColorProtocol.timeLimit + ColorProtocol.answerGrace);
    expect(_accepting(tester), isTrue);
    expect(find.byType(CountdownRing), findsNothing);
    await _type(tester, _spec(tester).number);
    expect(find.text('¡Muy bien!'), findsOneWidget);
    await _press(tester, 'Empezar las láminas');
    await _answerScreening(tester, (s) => s.number);
    await _press(tester, 'Hacer la práctica');
    await _show(tester);
    final practice = _spec(tester);
    await _mark(tester, {});
    await _press(tester, 'Repetir la práctica');
    await _show(tester);
    expect(_spec(tester).kind, PlateKind.ladderDemo);
    expect(_spec(tester).seed, isNot(practice.seed));
    await _mark(tester, _spec(tester).occupied);
    await _press(tester, 'Empezar las figuras');
    await _answerLadder(tester, (s) => s.occupied);
    expect((_results.single.correct, _results.single.total), (31, 31));
    expect(_results.single.timeouts, 0);
  });

  testWidgets('nunca revela si acertó', (tester) async {
    Future<List<String>> texts(bool correct) async {
      await _open(tester);
      await _toPlates(tester);
      await _answerScreening(tester, (s) => s.number);
      await _toLadder(tester);
      await _answerLadder(
        tester,
        (s) => correct ? s.occupied : {0, 1, 2, 3},
        count: 2,
      );
      return [
        for (final t in tester.widgetList<Text>(find.byType(Text)))
          t.data ?? '',
      ];
    }

    expect(await texts(true), await texts(false));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('segundo plano en los números: pausa y reemplaza la lámina', (
    tester,
  ) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerScreening(tester, (s) => s.number, count: 2);
    await _show(tester);
    final seen = _spec(tester);
    _lifecycle(tester, _toBackground);
    await tester.pump(const Duration(seconds: 30));
    _lifecycle(tester, _toForeground);
    await tester.pump();
    expect(_plate, findsNothing);
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await _press(tester, 'Continuar');
    expect(find.text('Lámina 3 de $_screening'), findsOneWidget);
    await _show(tester);
    expect(_spec(tester).kind, seen.kind);
    expect(_spec(tester).delta, seen.delta);
    expect(_spec(tester).number, isNot(seen.number));
    await _type(tester, _spec(tester).number);
    await _answerScreening(tester, (s) => s.number, count: _screening - 3);
    await _toLadder(tester);
    await _answerLadder(tester, (s) => s.occupied);
    expect(_results.single.correct, 31);
    expect(_results.single.records, hasLength(ColorProtocol.totalPlates));
  });

  testWidgets('segundo plano en la escalera, aun con la lámina ya oculta: '
      'cambia de cuadrantes y conserva tipo y nivel', (tester) async {
    await _open(tester);
    await _toPlates(tester);
    await _answerScreening(tester, (s) => s.number);
    await _toLadder(tester);
    await _answerLadder(tester, (s) => s.occupied, count: 3);
    await _show(tester);
    var seen = _spec(tester);
    // Con figuras, para comprobar los cuadrantes.
    while (seen.kind == PlateKind.blank) {
      await _mark(tester, {});
      await _show(tester);
      seen = _spec(tester);
    }
    final index = int.parse(
      RegExp(r'Lámina (\d+)')
          .firstMatch(
            tester
                .widgetList<Text>(find.byType(Text))
                .map((t) => t.data ?? '')
                .firstWhere((t) => t.startsWith('Lámina')),
          )!
          .group(1)!,
    );
    await _tap(
      tester,
      find.byKey(QuadrantPad.quadrantKey(seen.figures.first.quadrant)),
    );
    await tester.pump(ColorProtocol.ladderTimeLimit);
    expect(_plate, findsNothing);
    _lifecycle(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await _press(tester, 'Continuar');
    expect(find.text('Lámina $index de $_ladder'), findsOneWidget);
    await _show(tester);
    final now = _spec(tester);
    expect(now.kind, seen.kind);
    expect(now.level, seen.level);
    expect(now.occupied, isNot(seen.occupied));
    // Las marcas de la lámina vista se descartan.
    expect(
      tester.widget<QuadrantPad>(find.byType(QuadrantPad)).selected,
      isEmpty,
    );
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
    expect(find.text('Lámina 1 de $_screening'), findsOneWidget);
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

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    testWidgets('sin desbordes y láminas inmunes a la letra en $size', (
      tester,
    ) async {
      final stimuli = <List<Size>>[];
      for (final scale in [1.0, 1.5]) {
        final sizes = <Size>[];
        await _open(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        await _press(tester, 'Hacer la práctica');
        await _show(tester);
        sizes.add(tester.getSize(_plate));
        await _type(tester, null);
        await _press(tester, 'Empezar las láminas');
        for (var i = 0; i < _screening; i++) {
          await _show(tester);
          if (i == 0) {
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
        // Instrucciones con el ejemplo.
        expect(find.text('Visión del color: figuras'), findsOneWidget);
        expect(_plate, findsOneWidget);
        await _press(tester, 'Hacer la práctica');
        await _show(tester);
        await _mark(tester, {0, 3});
        await _press(tester, 'Empezar las figuras');
        for (var i = 0; i < _ladder; i++) {
          await _show(tester);
          if (i == 0) {
            sizes.add(tester.getSize(_plate));
            for (final q in [0, 1, 2, 3]) {
              await _tap(tester, find.byKey(QuadrantPad.quadrantKey(q)));
            }
            expect(tester.takeException(), isNull);
            for (final key in [
              QuadrantPad.quadrantKey(2),
              QuadrantPad.quadrantKey(3),
              QuadrantPad.doneKey,
              QuadrantPad.noneKey,
            ]) {
              expect(
                tester.getRect(find.byKey(key)).bottom,
                lessThanOrEqualTo(size.height),
              );
            }
            await _tap(tester, find.byKey(QuadrantPad.doneKey));
          } else {
            await _mark(tester, {});
          }
        }
        expect(tester.takeException(), isNull);
        expect(_results, hasLength(1));
        stimuli.add(sizes);
      }
      // ignore: avoid_print
      print('$size → láminas ${stimuli.first}');
      expect(stimuli.first, stimuli.last);
      for (final s in stimuli.first) {
        expect(s.shortestSide, greaterThan(150));
      }
    });
  }
}
