import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:eye_manager/features/result/domain/report_text.dart';
import 'package:eye_manager/features/result/presentation/result_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../color_vision/support/observers.dart';
import '../interpretation/session_fixture.dart';

const demo = CalibrationResult(
  distanceCm: 40,
  lux: 300,
  brightness: 1,
  demo: true,
);

Future<void> pump(
  WidgetTester tester,
  SessionResult s, {
  VoidCallback? onRestart,
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  // El resultado va apilado, para detectar si Atrás lo cierra.
  final nav = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: nav,
      theme: buildAppTheme(),
      home: const Text('INICIO'),
    ),
  );
  nav.currentState!
      .push(
        MaterialPageRoute<void>(
          builder: (_) =>
              ResultScreen(session: s, onRestart: onRestart ?? () {}),
        ),
      )
      .ignore();
  await tester.pumpAndSettle();
}

void has(String text) => expect(find.textContaining(text), findsWidgets);
void hasNot(String text) => expect(
  find.textContaining(RegExp(text, caseSensitive: false)),
  findsNothing,
);

void main() {
  test('Snellen con los valores normalizados', () {
    const expected = [20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200];
    for (final (t, x) in expected.indexed) {
      expect(snellen(t * 10), '20/$x');
    }
    expect(snellen(null), 'peor que 20/200');
    // Entre líneas: 20 × 10^LogMAR, redondeado.
    expect(snellen(32), '20/42');
    expect(snellen(12), '20/26');
    expect(snellen(104), '20/219');
  });

  test('dial y balance de enfoque de cerca: textos sin eje', () {
    RefractionResult r(List<int?> dial, List<DuochromeAnswer> duo) =>
        refractionResult(Eye.right, dialMeridians: dial, duochromeAnswers: duo);
    const red = DuochromeAnswer.red, eq = DuochromeAnswer.equal;
    expect(
      dialText(r([90, 100, null], [eq])),
      'Señal de astigmatismo moderado o alto: mismo grupo 2 de 3 veces',
    );
    expect(dialText(r([90, 150, 30], [eq])), 'Sin un grupo constante');
    expect(
      dialText(r([null, null, 90], [eq])),
      'Todas las líneas iguales (2 de 3 veces)',
    );
    expect(dialText(r([90], [eq])), 'Un grupo más negro (una sola respuesta)');
    expect(dialText(null), 'No realizada');
    expect(
      duochromeText(r([null], [red, red, eq, red])),
      'Más nítido en rojo (3 de 4 veces)',
    );
    expect(duochromeLabel, 'Balance de enfoque de cerca (experimental)');
  });

  testWidgets('sin hallazgos', (tester) async {
    await pump(tester, session());
    for (final t in [
      'EM-1',
      '30/11/2026 09:05',
      'Sin hallazgos en este tamizaje',
      'no se guarda',
      '20/20',
      'Todas las líneas iguales',
      'Igual en ambos',
      'miopía leve puede no detectarse',
      'resolución de la pantalla',
      'no están validados',
      'No es un diagnóstico ni reemplaza al optómetra u oftalmólogo',
      '40,0 cm',
      '300,0 lx',
      '100,0 %',
      'Brillo solicitado',
      'la distancia y la luz solo se comprueban al empezar',
      'pero no se mide',
      'puede favorecer las líneas horizontales y verticales',
    ]) {
      has(t);
    }
    hasNot('no válido');
    expect(find.byType(LogMarScale), findsNWidgets(2));
    expect(find.byType(ScoreScale), findsOneWidget);
  });

  testWidgets('derivación: motivos con valor y umbral', (tester) async {
    await pump(
      tester,
      session(
        centi: null,
        duo: DuochromeAnswer.red,
        dial: 3,
        correct: 13,
        type: ColorType.protan,
      ),
    );
    for (final t in [
      'Te recomendamos una revisión visual',
      'Derivar',
      'Ojo derecho: agudeza de cerca LogMAR peor que 1,0, peor que 0,3',
      'Agudeza reducida',
      'Dato orientativo',
      'No cambia la recomendación',
      'Señal de astigmatismo moderado o alto: mismo grupo 3 de 3 veces',
      'Balance de enfoque de cerca (experimental)',
      'Más nítido en rojo',
      'peor que 20/200',
      'Sospecha de dificultad rojo-verde',
      'tipo protán',
    ]) {
      has(t);
    }
    hasNot('sin hallazgos');
    hasNot('sospecha de miopía');
    // El eje no se muestra al usuario.
    hasNot('180°');
  });

  testWidgets('tipo no determinado y señal del dial sin eje', (tester) async {
    await pump(tester, session(centi: 20, dial: 6, correct: 5));
    has('Tipo no determinado');
    has('Señal de astigmatismo moderado o alto: mismo grupo 3 de 3 veces');
    hasNot('90°');
    has('20/32');
  });

  testWidgets('reducida sin señales: deriva sin inventar causa', (
    tester,
  ) async {
    await pump(tester, session(centi: 50, other: 50));
    has('Agudeza reducida');
    has('LogMAR 0,50, peor que 0,3');
    hasNot('causa');
  });

  testWidgets('0,2–0,3: sin hallazgos con nota y diferencia entre ojos', (
    tester,
  ) async {
    await pump(tester, session(centi: 30, other: 30, dial: 2));
    has('Agudeza dentro del criterio, cerca del límite');
    has('Sin hallazgos en este tamizaje');
    has('Nota. Ojo derecho: LogMAR 0,30 está dentro del criterio');
    has('se deriva solo si es peor que 0,3');
    has('Diferencia entre ojos');
    has('0,00 LogMAR');
    hasNot('conviene repetir');
    hasNot('te recomendamos');
  });

  testWidgets('diferencia entre ojos deriva', (tester) async {
    await pump(tester, session(centi: 20));
    has('Diferencia entre ojos de 0,20 LogMAR');
  });

  testWidgets('confiabilidad visible', (tester) async {
    await pump(tester, session());
    has('Confiabilidad de las respuestas');
    has('Alta');
  });

  testWidgets('señal orientativa con agudeza normal: sin hallazgos', (
    tester,
  ) async {
    await pump(tester, session(duo: DuochromeAnswer.green));
    has('Sin hallazgos en este tamizaje');
    has(
      'Dato orientativo: en el balance de enfoque de cerca (experimental) se '
      'vio más nítido el lado verde',
    );
    hasNot('conviene repetir');
    hasNot('aislado');
    hasNot('hipermetropía');
  });

  testWidgets('faceLost se advierte', (tester) async {
    await pump(tester, session(faceLost: true));
    has(
      'Ojo derecho: durante parte de la prueba no se pudo comprobar la '
      'distancia (rostro fuera de vista o cámara interrumpida).',
    );
    has('Sin hallazgos');
  });

  for (final (name, s) in [
    ('demo', session(calibration: demo)),
    ('demo con signos', session(calibration: demo, centi: 50, correct: 3)),
    ('incompleta', session()..color = null),
    ('vacía', SessionResult(code: 'X', date: DateTime(2026))),
  ]) {
    testWidgets('no válida: $name', (tester) async {
      await pump(tester, s);
      has('NO VÁLIDO');
      has('Resultado no válido');
      hasNot('sin hallazgos');
      hasNot('te recomendamos');
      expect(find.byType(LogMarScale), findsNWidgets(s.acuity.length));
      expect(find.text('NO VÁLIDO').hitTestable(), findsOneWidget);
    });
  }

  SessionResult signs(CalibrationResult c, [ColorType? type]) => session(
    calibration: c,
    centi: 50,
    duo: DuochromeAnswer.red,
    correct: 3,
    type: type,
  );
  // No válida por distancia (la luz ya no invalida desde el 07/12/2026).
  const dark = CalibrationResult(distanceCm: 60, lux: 300, brightness: 1);

  // En una sesión no válida ningún texto empieza por una clasificación.
  final classified = RegExp(
    r'^(Agudeza (normal|reducida|dentro)|Sospecha|Hallazgo|Dato orientativo|'
    r'Visión del color normal|Conviene repetir|Nota)',
  );

  for (final (type, label) in [
    (ColorType.protan, 'sospecha de tipo protán'),
    (ColorType.deutan, 'sospecha de tipo deután'),
    (null, 'tipo no determinado'),
  ]) {
    testWidgets('demo: clasificación solo como ejemplo, $type', (tester) async {
      await pump(tester, signs(demo, type));
      expect(find.text('Medición informativa, no válida'), findsNWidgets(3));
      for (final t in [
        'Ejemplo del clasificador: agudeza reducida.',
        'Ejemplo del clasificador: agudeza normal.',
        'Ejemplo del clasificador: sospecha de dificultad rojo-verde; $label.',
      ]) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.textContaining(classified), findsNothing);
    });
  }

  for (final (name, s) in [
    ('con signos', signs(dark, ColorType.protan)),
    ('normal', session(calibration: dark)),
    ('aislado', session(calibration: dark, dial: 2, correct: 15)),
    ('sin refracción', signs(dark)..refraction.clear()),
    ('sin calibración', signs(dark, ColorType.deutan)..calibration = null),
  ]) {
    testWidgets('no válida sin demo, $name: sin clasificación', (tester) async {
      await pump(tester, s);
      expect(find.text('Medición informativa, no válida'), findsNWidgets(3));
      for (final t in [
        'ejemplo del clasificador',
        'sospecha',
        'aislado',
        'agudeza normal',
        'agudeza reducida',
        'causa no determinada',
        'dato orientativo',
        'color normal',
        'conviene repetir',
        'protán',
        'deután',
        'tipo no determinado',
      ]) {
        hasNot(t);
      }
      // Las mediciones siguen visibles.
      expect(find.byType(LogMarScale), findsNWidgets(2));
      expect(find.byType(ScoreScale), findsOneWidget);
    });
  }

  testWidgets('no válida: lo no medido se sigue indicando', (tester) async {
    await pump(tester, SessionResult(code: 'X', date: DateTime(2026)));
    expect(find.text('Agudeza no medida'), findsNWidgets(2));
    has('Prueba no realizada');
    hasNot('Medición informativa');
  });

  testWidgets('Nueva evaluación pide confirmación', (tester) async {
    var n = 0;
    await pump(tester, session(), onRestart: () => n++);
    await tester.tap(find.text('Nueva evaluación'));
    await tester.pumpAndSettle();
    expect(n, 0);
    await tester.tap(find.text('Seguir viendo'));
    await tester.pumpAndSettle();
    expect(n, 0);
    has('Tu resultado');
    await tester.tap(find.text('Nueva evaluación'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar y empezar'));
    await tester.pumpAndSettle();
    expect(n, 1);
  });

  testWidgets('Atrás y salir no pierden el resultado', (tester) async {
    var n = 0;
    await pump(tester, session(), onRestart: () => n++);
    // Atrás abre el diálogo; un segundo Atrás solo lo cierra.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    has('¿Salir del resultado?');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir del resultado?'), findsNothing);
    has('Tu resultado');
    await tester.tap(find.byTooltip('Salir de la evaluación'));
    await tester.pumpAndSettle();
    has('¿Salir del resultado?');
    expect(n, 0);
    await tester.tap(find.text('Descartar y empezar'));
    await tester.pumpAndSettle();
    expect(n, 1);
  });

  testWidgets('doble toque en el diálogo no cierra el resultado', (
    tester,
  ) async {
    await pump(tester, session());
    await tester.tap(find.text('Nueva evaluación'));
    await tester.pumpAndSettle();
    final keep = tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, 'Seguir viendo'),
    );
    keep.onPressed!();
    keep.onPressed!();
    await tester.pumpAndSettle();
    has('Tu resultado');
    expect(find.text('INICIO'), findsNothing);
  });

  final cases = {
    'normal': session(),
    'derivar': session(
      centi: null,
      duo: DuochromeAnswer.green,
      dial: 6,
      correct: 3,
      faceLost: true,
      pauses: 3,
    ),
    'repetir': session(dial: 1, correct: 15),
    'demo': session(calibration: const CalibrationResult(demo: true)),
    'demo con signos': signs(const CalibrationResult(demo: true)),
    'no válida sin demo': signs(dark),
    'vacía': SessionResult(code: 'EM-123456789', date: DateTime(2026)),
    'perfil protán': session()
      ..color = simulatedColorResult(vision: Vision.protan),
    'perfil tritán': session()
      ..color = simulatedColorResult(vision: Vision.tritan),
    'perfil no válida': signs(dark)
      ..color = simulatedColorResult(vision: Vision.deutan),
  };
  for (final size in const [Size(384, 853), Size(320, 568)]) {
    for (final scale in [1.0, 1.5]) {
      for (final MapEntry(:key, value: s) in cases.entries) {
        testWidgets('sin desborde: $key $size ×$scale', (tester) async {
          await pump(tester, s, size: size, scale: scale);
          expect(tester.takeException(), isNull);
          // El aviso y la acción caben siempre, sin desplazarse.
          final button = tester.getRect(find.byType(PrimaryButton));
          expect(button.bottom, lessThanOrEqualTo(size.height));
          expect(
            find.textContaining('No es un diagnóstico').hitTestable(),
            findsOneWidget,
          );
          // La tarjeta de perfil, si la hay, también cabe al desplazarse.
          final bars = find.textContaining('Índice de error por eje');
          if (key.startsWith('perfil')) {
            await tester.scrollUntilVisible(
              bars,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            expect(find.textContaining('· '), findsWidgets);
          }
          await tester.tap(find.byType(PrimaryButton));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          has('¿Salir del resultado?');
        });
      }
    }
  }
}
