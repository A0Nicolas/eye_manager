import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/questionnaire/domain/cvsq.dart';
import 'package:eye_manager/features/questionnaire/presentation/questionnaire_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _H {
  final results = <QuestionnaireResult>[];
  var exits = 0;
}

Future<_H> _pump(
  WidgetTester tester, {
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final h = _H();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: QuestionnaireScreen(onDone: h.results.add, onExit: () => h.exits++),
    ),
  );
  return h;
}

/// Toca una opción visible y espera el avance.
Future<void> _choose(WidgetTester tester, String label) async {
  final f = find.widgetWithText(ChoiceTile, label);
  await tester.ensureVisible(f);
  await tester.pump();
  expect(f.hitTestable(), findsOneWidget, reason: label);
  await tester.tap(f);
  await tester.pump();
  await tester.pump(QuestionnaireScreen.advance);
  expect(tester.takeException(), isNull);
}

Future<void> _back(WidgetTester tester) async {
  await tester.tap(find.text('Atrás'));
  await tester.pump();
}

Future<void> _start(WidgetTester tester) async {
  await tester.tap(find.text('Empezar'));
  await tester.pump();
}

/// Responde un síntoma: frecuencia y, si aplica, intensidad.
Future<void> _symptom(
  WidgetTester tester,
  CvsqFrequency f, [
  CvsqIntensity? i,
]) async {
  await _choose(tester, f.label);
  if (i != null) await _choose(tester, i.label);
}

void main() {
  testWidgets('recorrido completo con lentes', (tester) async {
    final h = await _pump(tester);
    expect(find.text('Antes de empezar'), findsOneWidget);
    await _start(tester);
    expect(find.text('Pregunta 1 de 19'), findsOneWidget);
    await _choose(tester, '25 a 39 años');
    await _choose(tester, 'Sí');
    expect(find.text('¿Los llevas puestos ahora?'), findsOneWidget);
    await _choose(tester, 'No');
    for (var i = 0; i < 16; i++) {
      expect(find.text('Pregunta ${i + 4} de 19'), findsOneWidget);
      expect(find.text(cvsqItems[i]), findsOneWidget);
      expect(find.text('¿Con qué intensidad?'), findsNothing);
      switch (i % 3) {
        case 0:
          await _symptom(tester, CvsqFrequency.never);
        case 1:
          await _symptom(
            tester,
            CvsqFrequency.occasionally,
            CvsqIntensity.moderate,
          );
        default:
          await _symptom(tester, CvsqFrequency.often, CvsqIntensity.intense);
      }
    }
    final r = h.results.single;
    expect(r.ageRange, AgeRange.from25to39);
    expect(r.wearsCorrection, isTrue);
    expect(r.correctionOn, isFalse);
    expect(r.answers, hasLength(16));
    expect(r.answers[0].intensity, isNull);
    expect(r.answers[1].intensity, CvsqIntensity.moderate);
    // 5 × 1 + 5 × 2.
    expect(r.score, 15);
    expect(r.positive, isTrue);
    // Un toque más no responde de nuevo.
    await tester.tap(find.widgetWithText(ChoiceTile, 'Nunca'));
    await tester.pump(QuestionnaireScreen.advance);
    expect(h.results, hasLength(1));
  });

  testWidgets('sin lentes no pregunta si los lleva puestos', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    await _choose(tester, '18 a 24 años');
    await _choose(tester, 'No');
    expect(find.text('Ardor'), findsOneWidget);
    expect(find.text('Pregunta 3 de 18'), findsOneWidget);
    for (var i = 0; i < 16; i++) {
      await _symptom(tester, CvsqFrequency.never);
    }
    final r = h.results.single;
    expect((r.wearsCorrection, r.correctionOn, r.score), (false, null, 0));
    expect(r.positive, isFalse);
  });

  testWidgets('Atrás conserva las respuestas y permite cambiarlas', (
    tester,
  ) async {
    final h = await _pump(tester);
    await _start(tester);
    await _choose(tester, '40 años o más');
    await _choose(tester, 'Sí');
    await _choose(tester, 'Sí');
    await _symptom(tester, CvsqFrequency.often, CvsqIntensity.intense);
    expect(find.text('Picor'), findsOneWidget);
    await _back(tester);
    expect(find.text('Ardor'), findsOneWidget);
    // Se ve lo elegido, con intensidad a la vista.
    bool selected(String label) => tester
        .widget<ChoiceTile>(find.widgetWithText(ChoiceTile, label))
        .selected;
    expect(selected('A menudo o siempre'), isTrue);
    expect(selected('Intensa'), isTrue);
    // Cambiar a "Nunca" quita la intensidad y avanza.
    await _symptom(tester, CvsqFrequency.never);
    expect(find.text('Picor'), findsOneWidget);
    // Volver hasta "¿Usas lentes?" y cambiar a "No" quita la pregunta de
    // lentes puestos.
    for (var i = 0; i < 3; i++) {
      await _back(tester);
    }
    expect(find.text('¿Usas lentes o lentes de contacto?'), findsOneWidget);
    await _choose(tester, 'No');
    expect(find.text('Ardor'), findsOneWidget);
    for (var i = 0; i < 16; i++) {
      await _symptom(tester, CvsqFrequency.never);
    }
    final r = h.results.single;
    expect(r.ageRange, AgeRange.from40);
    expect(r.wearsCorrection, isFalse);
    expect(r.correctionOn, isNull);
    expect(r.answers.first.frequency, CvsqFrequency.never);
    expect(r.score, 0);
  });

  testWidgets('Atrás en la primera pregunta vuelve a la introducción', (
    tester,
  ) async {
    await _pump(tester);
    await _start(tester);
    await _back(tester);
    expect(find.text('Antes de empezar'), findsOneWidget);
  });

  testWidgets('toque doble: no responde la pregunta siguiente', (tester) async {
    await _pump(tester);
    await _start(tester);
    await tester.tap(find.widgetWithText(ChoiceTile, '18 a 24 años'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(ChoiceTile, '25 a 39 años'));
    await tester.pump(QuestionnaireScreen.advance);
    expect(find.text('¿Usas lentes o lentes de contacto?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceTile, 'Sí'));
    await tester.pump();
    // Durante el avance, Atrás tampoco responde.
    await _back(tester);
    await tester.pump(QuestionnaireScreen.advance);
    expect(find.text('¿Los llevas puestos ahora?'), findsOneWidget);
    await _back(tester);
    await _back(tester);
    final age = tester.widget<ChoiceTile>(
      find.widgetWithText(ChoiceTile, '18 a 24 años'),
    );
    expect(age.selected, isTrue);
  });

  testWidgets('salir y desmontar durante el avance', (tester) async {
    final h = await _pump(tester);
    await _start(tester);
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    expect(h.exits, 1);
    await tester.tap(find.widgetWithText(ChoiceTile, '18 a 24 años'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(QuestionnaireScreen.advance);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semántica: opciones como elección única', (tester) async {
    final sem = tester.ensureSemantics();
    await _pump(tester);
    await _start(tester);
    await _choose(tester, '18 a 24 años');
    await _choose(tester, 'No');
    expect(
      find.bySemanticsLabel(RegExp('^Ocasionalmente. Episodios sueltos')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Ardor'), findsOneWidget);
    sem.dispose();
  });

  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('sin desbordes $size x$scale', (tester) async {
        final h = await _pump(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
        await _start(tester);
        await _choose(tester, '40 años o más');
        await _choose(tester, 'Sí');
        await _choose(tester, 'Sí');
        for (var i = 0; i < 16; i++) {
          // Todas las opciones se alcanzan, y Atrás siempre está a la vista.
          expect(find.text('Atrás').hitTestable(), findsOneWidget);
          await _symptom(tester, CvsqFrequency.often, CvsqIntensity.intense);
        }
        expect(h.results.single.score, cvsqMaxScore);
      });
    }
  }
}
