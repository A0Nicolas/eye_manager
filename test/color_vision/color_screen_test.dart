import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:eye_manager/features/color_vision/presentation/color_test_screen.dart';
import 'package:eye_manager/features/color_vision/presentation/plate_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _frame = Duration(milliseconds: 16);
final _plate = find.byType(PlateView);
final _results = <ColorResult>[];
var _exits = 0;

/// Tecla o botón; el último, porque el anillo también muestra cifras.
Finder _key(String label) => find.text(label).last;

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

PlateSpec _spec(WidgetTester tester) =>
    tester.widget<PlateView>(_plate).plate.spec;

bool _accepting(WidgetTester tester) =>
    tester.widget<NumericKeypad>(find.byType(NumericKeypad)).enabled;

/// Avanza el blanco hasta que se aceptan respuestas.
Future<void> _showPlate(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
  await tester.pump(plateGap);
  expect(_plate, findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tester.pump(_frame);
  }
}

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(_key(label));
  await tester.pump();
}

Future<void> _toScored(WidgetTester tester) async {
  await _press(tester, 'Hacer la práctica');
  await _showPlate(tester);
  expect(_spec(tester).kind, PlateKind.practice);
  await _press(tester, '0');
  await _press(tester, 'Comenzar la prueba');
}

/// Responde [n] láminas, las primeras [correct] bien.
Future<void> _answer(WidgetTester tester, int n, int correct) async {
  for (var i = 0; i < n; i++) {
    await _showPlate(tester);
    final d = _spec(tester).digit;
    await _press(tester, '${i < correct ? d : (d + 1) % 10}');
  }
}

Future<void> _classifyAll(
  WidgetTester tester,
  String Function(PlateSpec spec) answer,
) async {
  await _press(tester, 'Continuar');
  for (var i = 0; i < 4; i++) {
    await _showPlate(tester);
    expect(_spec(tester).kind, PlateKind.classification);
    await _press(tester, answer(_spec(tester)));
  }
}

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
  testWidgets('recorrido completo con 21 aciertos', (tester) async {
    await _open(tester);
    await _toScored(tester);
    await _answer(tester, 21, 21);
    await tester.pump(const Duration(seconds: 5));
    final r = _results.single;
    expect((r.correct, r.total, r.timeouts, r.type), (21, 21, 0, null));
    expect(r.outcome, ColorOutcome.normal);
  });

  testWidgets('recorrido con 0 aciertos: clasifica como protán', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    for (var i = 0; i < 21; i++) {
      await _showPlate(tester);
      await _press(tester, 'No veo número');
    }
    expect(_results, isEmpty);
    await _classifyAll(tester, (s) => 'El ${s.secondDigit}');
    final r = _results.single;
    expect((r.correct, r.timeouts, r.type), (0, 0, ColorType.protan));
  });

  for (final (name, answer, type) in [
    ('deután', (PlateSpec s) => 'El ${s.digit}', ColorType.deutan),
    (
      'no concluyente',
      (PlateSpec _) => 'Ambos por igual',
      ColorType.undetermined,
    ),
    ('ninguno', (PlateSpec _) => 'Ninguno', ColorType.undetermined),
  ]) {
    testWidgets('13 aciertos: $name', (tester) async {
      await _open(tester);
      await _toScored(tester);
      await _answer(tester, 21, 13);
      await _classifyAll(tester, answer);
      expect(_results.single.correct, 13);
      expect(_results.single.type, type);
    });
  }

  for (final n in [14, 16, 17]) {
    testWidgets('$n aciertos no pasa a clasificación', (tester) async {
      await _open(tester);
      await _toScored(tester);
      await _answer(tester, 21, n);
      expect(_results.single.correct, n);
      expect(_results.single.type, isNull);
    });
  }

  testWidgets('las opciones siguen el lado de cada dígito', (tester) async {
    await _open(tester);
    await _toScored(tester);
    await _answer(tester, 21, 0);
    await _press(tester, 'Continuar');
    for (var i = 0; i < 4; i++) {
      await _showPlate(tester);
      final s = _spec(tester);
      final first = tester.getCenter(find.text('El ${s.digit}')).dx;
      final second = tester.getCenter(find.text('El ${s.secondDigit}')).dx;
      expect(first < second, s.firstOnLeft);
      // Sin límite de tiempo.
      await tester.pump(const Duration(minutes: 1));
      expect(_plate, findsOneWidget);
      await _press(tester, 'Ninguno');
    }
    expect(_results.single.timeouts, 0);
  });

  testWidgets('el tiempo agotado cuenta como fallo y como timeout', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    for (var i = 0; i < 21; i++) {
      await _showPlate(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(_plate, findsNothing);
    }
    await _classifyAll(tester, (_) => 'Ninguno');
    expect(_results.single.correct, 0);
    expect(_results.single.timeouts, 21);
  });

  testWidgets('el límite es de 3 s exactos desde que se ve la lámina', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    for (var i = 0; i < 3; i++) {
      await tester.pump(_frame);
    }
    await tester.pump(plateGap);
    var frames = 0;
    while (!_accepting(tester)) {
      await tester.pump(_frame);
      expect(++frames, lessThan(5));
    }
    // La cuenta empieza un cuadro antes de que el teclado se vea activo.
    await tester.pump(const Duration(milliseconds: 2980));
    expect(_plate, findsOneWidget);
    expect(_accepting(tester), isTrue);
    await tester.pump(const Duration(milliseconds: 20));
    expect(_plate, findsNothing);
  });

  testWidgets('el anillo sigue al reloj aunque se pierdan cuadros', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    await _showPlate(tester);
    CountdownRing ring() => tester.widget(find.byType(CountdownRing));
    expect(ring().seconds, 3);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(ring().seconds, 2);
    expect(ring().remaining, closeTo(0.5, 0.03));
    await tester.pump(const Duration(milliseconds: 1000));
    expect(ring().seconds, 1);
  });

  testWidgets('doble toque: solo cuenta uno', (tester) async {
    await _open(tester);
    await _toScored(tester);
    await _showPlate(tester);
    final d = _key('${_spec(tester).digit}');
    final other = _key('${(_spec(tester).digit + 1) % 10}');
    await tester.tap(d);
    await tester.tap(other);
    await tester.pump();
    expect(_plate, findsNothing);
    expect(_accepting(tester), isFalse);
    // Durante el blanco los toques no responden la lámina siguiente.
    await tester.tap(other);
    await tester.pump(_frame);
    expect(find.text('Lámina 2 de 21'), findsOneWidget);
    await _answer(tester, 20, 20);
    expect(_results.single.correct, 21);
  });

  testWidgets('dos dedos en dos teclas a la vez: una respuesta', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    await _showPlate(tester);
    final a = await tester.startGesture(tester.getCenter(_key('1')));
    final b = await tester.startGesture(tester.getCenter(_key('2')));
    await a.up();
    await b.up();
    await tester.pump();
    expect(find.text('Lámina 2 de 21'), findsOneWidget);
  });

  testWidgets('práctica: se puede repetir y no puntúa', (tester) async {
    await _open(tester);
    await _press(tester, 'Hacer la práctica');
    await _showPlate(tester);
    final first = _spec(tester);
    await _press(tester, '${first.digit}');
    await _press(tester, 'Repetir la práctica');
    await _showPlate(tester);
    expect(_spec(tester).digit, isNot(first.digit));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Práctica terminada'), findsOneWidget);
    await _press(tester, 'Comenzar la prueba');
    await _answer(tester, 21, 21);
    expect(_results.single.correct, 21);
    expect(_results.single.timeouts, 0);
  });

  testWidgets('nunca revela si acertó', (tester) async {
    Future<List<String>> texts(bool correct) async {
      await _open(tester);
      await _toScored(tester);
      await _answer(tester, 1, correct ? 1 : 0);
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
    await _toScored(tester);
    await _answer(tester, 2, 2);
    await _showPlate(tester);
    final seen = _spec(tester);
    _lifecycle(tester, _toBackground);
    await tester.pump(const Duration(seconds: 30));
    _lifecycle(tester, _toForeground);
    await tester.pump();
    expect(_plate, findsNothing);
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    await _press(tester, 'Continuar');
    expect(find.text('Lámina 3 de 21'), findsOneWidget);
    await _answer(tester, 19, 19);
    expect(_results.single.correct, 21);
    expect(_results.single.timeouts, 0);
    expect(seen.kind, PlateKind.scored);
  });

  testWidgets('la lámina de reemplazo es otra del mismo tipo', (tester) async {
    await _open(tester);
    await _press(tester, 'Hacer la práctica');
    Future<void> check(PlateKind kind) async {
      await _showPlate(tester);
      final seen = _spec(tester);
      _lifecycle(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      await tester.pump();
      expect(_plate, findsNothing);
      await _press(tester, 'Continuar');
      await _showPlate(tester);
      expect(seen.kind, kind);
      expect(_spec(tester).kind, kind);
      expect(_spec(tester).digit, isNot(seen.digit));
      expect(_spec(tester).seed, isNot(seen.seed));
    }

    await check(PlateKind.practice);
    await _press(tester, '1');
    await _press(tester, 'Comenzar la prueba');
    await check(PlateKind.scored);
    await _press(tester, 'No veo número');
    for (var i = 0; i < 20; i++) {
      await _showPlate(tester);
      await _press(tester, 'No veo número');
    }
    await _press(tester, 'Continuar');
    await check(PlateKind.classification);
    await _press(tester, 'Ninguno');
    expect(_results, isEmpty);
  });

  testWidgets('segundo plano durante el blanco no pierde láminas', (
    tester,
  ) async {
    await _open(tester);
    await _toScored(tester);
    await tester.pump(_frame);
    _lifecycle(tester, _toBackground);
    await tester.pump(const Duration(seconds: 5));
    _lifecycle(tester, _toForeground);
    await tester.pump(const Duration(seconds: 5));
    expect(_plate, findsNothing);
    await _press(tester, 'Continuar');
    await _answer(tester, 21, 21);
    expect(_results.single.correct, 21);
  });

  testWidgets('el diálogo de salida también pausa la lámina', (tester) async {
    await _open(tester);
    await _toScored(tester);
    await _showPlate(tester);
    showExitDialog(tester.element(find.byType(ColorTestScreen)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
    expect(_plate, findsNothing);
    await _press(tester, 'Seguir evaluando');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Prueba en pausa'), findsOneWidget);
    await _press(tester, 'Continuar');
    await _answer(tester, 21, 21);
    expect(_results.single.correct, 21);
  });

  testWidgets('el botón de salir llama a onExit', (tester) async {
    await _open(tester);
    await _toScored(tester);
    await _showPlate(tester);
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    await tester.pump(_frame);
    expect(_exits, 1);
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    testWidgets('sin desbordes y lámina inmune a la letra en $size', (
      tester,
    ) async {
      final plates = <List<Size>>[];
      for (final scale in [1.0, 1.5]) {
        final sizes = <Size>[];
        await _open(tester, size: size, scale: scale);
        await _press(tester, 'Hacer la práctica');
        await _showPlate(tester);
        sizes.add(tester.getSize(_plate));
        await tester.tap(find.text('No veo número'));
        await tester.pump();
        final repeat = find.text('Comenzar la prueba');
        await tester.ensureVisible(repeat);
        await _press(tester, 'Comenzar la prueba');
        for (var i = 0; i < 21; i++) {
          await _showPlate(tester);
          if (i == 0) {
            sizes.add(tester.getSize(_plate));
            for (final label in ['1', '5', '0', 'No veo número']) {
              final r = tester.getRect(_key(label));
              expect(r.bottom, lessThanOrEqualTo(size.height));
            }
          }
          await _press(tester, 'No veo número');
        }
        await _press(tester, 'Continuar');
        await _showPlate(tester);
        sizes.add(tester.getSize(_plate));
        final none = tester.getRect(find.text('Ninguno'));
        expect(none.bottom, lessThanOrEqualTo(size.height));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        plates.add(sizes);
      }
      // ignore: avoid_print
      print('$size → láminas ${plates.first}');
      expect(plates.first, plates.last);
      for (final s in plates.first) {
        expect(s.shortestSide, greaterThan(200));
      }
    });
  }
}
