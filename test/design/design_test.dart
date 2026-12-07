import 'dart:math' as math;

import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/home/home_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _sizes = [Size(384, 853), Size(320, 568), Size(320, 853)];
const _scales = [1.0, 1.5];

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1.875; // 300 dpi
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(key: UniqueKey(), theme: buildAppTheme(), home: home),
  );
  await tester.pumpAndSettle();
}

Widget _page(Widget child) => Scaffold(
  body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child),
);

const _long =
    'Texto bastante largo para comprobar que el componente se ajusta a varias '
    'líneas sin desbordarse';

void _noop() {}

Map<String, Widget> _components() => {
  'PrimaryButton': const PrimaryButton(
    label: _long,
    onPressed: _noop,
    icon: Icons.check,
  ),
  'PrimaryButton deshabilitado': const PrimaryButton(
    label: 'Continuar',
    onPressed: null,
  ),
  'SecondaryButton': const SecondaryButton(
    label: _long,
    onPressed: _noop,
    icon: Icons.check,
  ),
  'AppCard': const AppCard(child: Text(_long)),
  for (final k in StatusKind.values) ...{
    'StatusChip $k': StatusChip(label: _long, kind: k),
    'ConditionTile $k': ConditionTile(
      icon: Icons.straighten,
      title: 'Distancia al rostro',
      value: _long,
      kind: k,
      hint: _long,
    ),
    'ConditionTile corto $k': ConditionTile(
      icon: Icons.light_mode,
      title: 'Luz',
      value: '320 lx',
      kind: k,
    ),
    'ResultCard $k': ResultCard(
      title: _long,
      kind: k,
      headline: _long,
      detail: _long,
      statusLabel: _long,
      child: const LogMarScale(centi: 30),
    ),
    'NoticeBanner $k': NoticeBanner(message: _long, kind: k),
  },
  for (final s in DistanceStatus.values) ...{
    'DistanceMeter $s': DistanceMeter(status: s),
    'DistanceMeter $s con valor': DistanceMeter(status: s, distanceCm: 140.4),
  },
  for (final s in FlowStep.values)
    'FlowProgress $s': FlowProgress(
      current: s.number,
      total: FlowStep.values.length,
      label: s.label,
    ),
  for (final e in Eye.values) ...{
    'EyeBadge $e': EyeBadge(eye: e),
    'CoveredEye $e': CoveredEyeIllustration(eye: e),
  },
  'PhoneDistance': const PhoneDistanceIllustration(),
  'Landolt': const LandoltIllustration(),
  'Dial': const DialIllustration(),
  'Duochrome': const DuochromeIllustration(),
  'Plates': const PlatesIllustration(),
  'Ruler': const RulerIllustration(),
  'GoodLight': const GoodLightIllustration(),
  'BrandMark': const BrandMark(),
  'NumericKeypad': NumericKeypad(onDigit: (_) {}, onNone: _noop),
  'NumericKeypad sin opción': NumericKeypad(onDigit: (_) {}),
  'CountdownRing': const CountdownRing(remaining: 0.4, seconds: 10),
  'DirectionPad': DirectionPad(onDirection: (_) {}, onUnsure: _noop),
  for (final s in [true, false])
    'ChoiceTile $s': ChoiceTile(
      label: _long,
      subtitle: _long,
      selected: s,
      onTap: _noop,
      leading: const Icon(Icons.circle),
    ),
  for (final c in [null, 0, 10, 30, 32, 100, 104])
    'LogMarScale $c': LogMarScale(centi: c, label: _long),
  for (final s in [0, 13, 14, 16, 17, 21])
    'ScoreScale $s': ScoreScale(score: s, total: 21),
};

Map<String, Widget> _screens() => {
  'HomeScreen': const HomeScreen(onStart: _noop),
  for (final s in FlowStep.values)
    'FlowScaffold $s': FlowScaffold(
      title: _long,
      step: s,
      onExit: _noop,
      footer: const Column(
        children: [
          PrimaryButton(label: 'Continuar', onPressed: _noop),
          SizedBox(height: 8),
          SecondaryButton(label: _long, onPressed: _noop),
        ],
      ),
      body: const Text('$_long $_long $_long $_long'),
    ),
  'FlowScaffold mínimo': const FlowScaffold(
    title: 'Resultado',
    step: FlowStep.result,
    body: Text('Cuerpo'),
  ),
  'InstructionView': const InstructionView(
    title: _long,
    step: FlowStep.acuity,
    illustration: LandoltIllustration(),
    points: [_long, _long, _long],
    primaryLabel: 'Estoy listo',
    onPrimary: _noop,
    onExit: _noop,
    notice: _long,
    badge: EyeBadge(eye: Eye.right),
  ),
  'TestScaffold teclado': TestScaffold(
    onExit: _noop,
    header: const Row(
      children: [
        Expanded(child: Text('Lámina 3 de 21')),
        CountdownRing(remaining: 0.5, seconds: 2),
      ],
    ),
    body: const Center(child: SizedBox.square(dimension: 100)),
    footer: NumericKeypad(onDigit: (_) {}, onNone: _noop),
  ),
  'TestScaffold flechas': TestScaffold(
    body: const Center(child: SizedBox.square(dimension: 32)),
    footer: DirectionPad(onDirection: (_) {}, onUnsure: _noop),
  ),
  'TestScaffold cabecera larga': const TestScaffold(
    header: Text('$_long $_long $_long $_long $_long'),
    body: SizedBox(),
  ),
};

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final size in _sizes) {
    for (final scale in _scales) {
      final at = '${size.width.round()}x${size.height.round()} a $scale';
      testWidgets('componentes sin desbordes $at', (tester) async {
        for (final MapEntry(:key, :value) in _components().entries) {
          await _pump(tester, _page(value), size: size, scale: scale);
          expect(tester.takeException(), isNull, reason: key);
        }
      });
      for (final MapEntry(:key, :value) in _screens().entries) {
        testWidgets('$key sin desbordes $at', (tester) async {
          final handle = tester.ensureSemantics();
          await _pump(tester, value, size: size, scale: scale);
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          handle.dispose();
        });
      }
      testWidgets('diálogo de salida sin desbordes $at', (tester) async {
        await _pump(tester, _page(const SizedBox()), size: size, scale: scale);
        showExitDialog(tester.element(find.byType(Scaffold)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Salir'), findsOneWidget);
      });
    }
  }

  testWidgets('controles: área táctil y etiquetas', (tester) async {
    final handle = tester.ensureSemantics();
    for (final w in [
      NumericKeypad(onDigit: (_) {}, onNone: _noop),
      DirectionPad(onDirection: (_) {}, onUnsure: _noop),
      const ChoiceTile(label: 'Rojo', selected: false, onTap: _noop),
      const PrimaryButton(label: 'Continuar', onPressed: _noop),
      const SecondaryButton(label: 'Volver', onPressed: _noop),
    ]) {
      await _pump(tester, _page(w), size: const Size(320, 853));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    }
    handle.dispose();
  });

  group('contraste AA', () {
    final text = <String, (Color, Color)>{
      for (final k in StatusKind.values) ...{
        '$k sobre suave': (k.color, k.soft),
        '$k sobre blanco': (k.color, AppColors.surface),
        'texto sobre $k': (AppColors.ink, k.soft),
      },
      for (final bg in [
        AppColors.surface,
        AppColors.background,
        AppColors.surfaceMuted,
        AppColors.tealSoft,
      ]) ...{
        'ink $bg': (AppColors.ink, bg),
        'inkMuted $bg': (AppColors.inkMuted, bg),
        'teal $bg': (AppColors.teal, bg),
      },
      'botón': (AppColors.onDark, AppColors.teal),
      'botón deshabilitado': (AppColors.disabledInk, AppColors.disabledSurface),
      for (final bg in [AppColors.navy, AppColors.navyLight]) ...{
        'onDark $bg': (AppColors.onDark, bg),
        'onDarkMuted $bg': (AppColors.onDarkMuted, bg),
        'tealBright $bg': (AppColors.tealBright, bg),
      },
      'tecla': (AppColors.testInk, AppColors.testSurface),
      'tecla presionada': (AppColors.testInk, AppColors.testPressed),
      'tecla deshabilitada': (AppColors.testDisabledInk, AppColors.testSurface),
    };
    for (final MapEntry(:key, :value) in text.entries) {
      test('texto: $key', () {
        expect(_contrast(value.$1, value.$2), greaterThanOrEqualTo(4.5));
      });
    }
    for (final (fg, bg) in [
      (AppColors.outline, AppColors.surface),
      (AppColors.outline, AppColors.background),
      (AppColors.testOutline, AppColors.testWhite),
      (AppColors.testOutline, AppColors.testSurface),
    ]) {
      test('borde de control: $fg sobre $bg', () {
        expect(_contrast(fg, bg), greaterThanOrEqualTo(3));
      });
    }
  });

  testWidgets('el teclado devuelve cada dígito y "No veo número"', (t) async {
    final got = <int>[];
    var none = 0;
    await _pump(
      t,
      _page(NumericKeypad(onDigit: got.add, onNone: () => none++)),
    );
    for (var d = 0; d <= 9; d++) {
      await t.tap(find.text('$d'));
    }
    await t.tap(find.text('No veo número'));
    expect(got, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    expect(none, 1);
  });

  testWidgets('teclado y flechas deshabilitados no responden', (t) async {
    var n = 0;
    await _pump(
      t,
      _page(
        Column(
          children: [
            NumericKeypad(
              onDigit: (_) => n++,
              onNone: () => n++,
              enabled: false,
            ),
            DirectionPad(
              onDirection: (_) => n++,
              onUnsure: () => n++,
              enabled: false,
            ),
          ],
        ),
      ),
    );
    await t.tap(find.text('5'));
    await t.tap(find.text('No veo número'));
    await t.tap(find.byIcon(Icons.arrow_upward_rounded));
    await t.tap(find.text('No la distingo'));
    expect(n, 0);
  });

  testWidgets('las flechas devuelven su dirección y posición', (t) async {
    final got = <OptotypeDirection>[];
    var unsure = 0;
    await _pump(
      t,
      _page(DirectionPad(onDirection: got.add, onUnsure: () => unsure++)),
    );
    for (final d in OptotypeDirection.values) {
      await t.tap(find.byKey(ValueKey(d)));
    }
    await t.tap(find.text('No la distingo'));
    expect(got, OptotypeDirection.values);
    expect(unsure, 1);
    Offset at(OptotypeDirection d) => t.getCenter(find.byKey(ValueKey(d)));
    expect(
      at(OptotypeDirection.left).dx,
      lessThan(at(OptotypeDirection.right).dx),
    );
    expect(
      at(OptotypeDirection.up).dy,
      lessThan(at(OptotypeDirection.down).dy),
    );
    // Rejilla 3 × 3: diagonales en las esquinas y «No la distingo» al centro.
    final center = t.getCenter(find.byKey(DirectionPad.unsureKey));
    expect(at(OptotypeDirection.upLeft).dx, at(OptotypeDirection.left).dx);
    expect(at(OptotypeDirection.upLeft).dy, at(OptotypeDirection.up).dy);
    expect(at(OptotypeDirection.downRight).dx, at(OptotypeDirection.right).dx);
    expect(at(OptotypeDirection.downRight).dy, at(OptotypeDirection.down).dy);
    expect(center.dx, closeTo(at(OptotypeDirection.up).dx, 0.5));
    expect(center.dy, closeTo(at(OptotypeDirection.left).dy, 0.5));
    // Botones de al menos 56 dp de alto.
    for (final d in OptotypeDirection.values) {
      expect(
        t.getSize(find.byKey(ValueKey(d))).height,
        greaterThanOrEqualTo(56),
      );
    }
  });

  testWidgets('sin diagonales: deshabilitadas, sin respuesta', (t) async {
    final got = <OptotypeDirection>[];
    await _pump(t, _page(DirectionPad(onDirection: got.add, diagonals: false)));
    for (final d in OptotypeDirection.values) {
      await t.tap(find.byKey(ValueKey(d)));
    }
    expect(got, [
      for (final d in OptotypeDirection.values)
        if (!d.diagonal) d,
    ]);
  });

  testWidgets('el medidor indica hacia dónde moverse', (t) async {
    for (final (s, text) in [
      (DistanceStatus.tooClose, 'Aléjate un poco'),
      (DistanceStatus.tooFar, 'Acércate un poco'),
      (DistanceStatus.faceTurned, 'Mira de frente'),
    ]) {
      await _pump(t, _page(DistanceMeter(status: s, distanceCm: 50)));
      expect(find.text(text), findsOneWidget);
      expect(find.text('50 cm'), findsOneWidget);
    }
  });

  testWidgets('EyeBadge nombra el ojo evaluado y el tapado', (t) async {
    await _pump(t, _page(const EyeBadge(eye: Eye.right)));
    expect(find.text('Evaluamos tu ojo derecho'), findsOneWidget);
    expect(find.text('Tápate el izquierdo, sin presionar'), findsOneWidget);
  });

  testWidgets('escalas: umbrales y valor peor que 1,0', (t) async {
    final h = t.ensureSemantics();
    for (final (centi, text) in [
      (10, 'LogMAR 0,10. Dentro'),
      (30, 'LogMAR 0,30. Dentro'),
      (32, 'LogMAR 0,32. Fuera'),
      (104, 'LogMAR 1,04. Fuera'),
      (null, 'LogMAR Peor que 1,0. Fuera'),
    ]) {
      await _pump(t, _page(LogMarScale(centi: centi)));
      expect(find.bySemanticsLabel(RegExp(text)), findsOneWidget);
    }
    for (final (score, text) in [
      (13, 'Sospecha rojo-verde'),
      (14, 'Conviene repetir'),
      (16, 'Conviene repetir'),
      (17, 'Normal'),
    ]) {
      await _pump(t, _page(ScoreScale(score: score, total: 21)));
      expect(
        find.bySemanticsLabel('Aciertos: $score de 21. $text.'),
        findsOneWidget,
      );
    }
    h.dispose();
  });

  testWidgets('ChoiceTile: toque y selección accesible', (t) async {
    final h = t.ensureSemantics();
    var n = 0;
    await _pump(
      t,
      _page(ChoiceTile(label: 'Rojo', selected: true, onTap: () => n++)),
    );
    await t.tap(find.text('Rojo'));
    expect(n, 1);
    expect(
      t.getSemantics(find.bySemanticsLabel('Rojo')),
      isSemantics(
        isButton: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    h.dispose();
  });

  testWidgets('salir: botón y Atrás del sistema llaman onExit', (t) async {
    for (final build in <Widget Function(VoidCallback)>[
      (f) => FlowScaffold(
        title: 'T',
        step: FlowStep.color,
        body: const SizedBox(),
        onExit: f,
      ),
      (f) => TestScaffold(body: const SizedBox(), onExit: f),
    ]) {
      var n = 0;
      await _pump(t, build(() => n++));
      await t.tap(find.byTooltip('Salir de la evaluación'));
      expect(n, 1);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(n, 2);
    }
  });

  testWidgets('TestScaffold es blanco y no deja animaciones', (t) async {
    await _pump(
      t,
      TestScaffold(
        body: const SizedBox(),
        footer: DirectionPad(onDirection: (_) {}),
      ),
    );
    expect(
      t.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      AppColors.testWhite,
    );
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('diálogo de salida: confirma, sigue o se descarta', (t) async {
    for (final (action, expected) in <(Future<void> Function(), bool)>[
      (() => t.tap(find.text('Salir')), true),
      (() => t.tap(find.text('Seguir evaluando')), false),
      (() => t.tapAt(const Offset(4, 4)), false),
    ]) {
      await _pump(t, _page(const SizedBox()));
      bool? result;
      showExitDialog(t.element(find.byType(Scaffold))).then((v) => result = v);
      await t.pumpAndSettle();
      await action();
      await t.pumpAndSettle();
      expect(result, expected);
    }
  });

  testWidgets('HomeScreen informa y permite comenzar', (t) async {
    var n = 0;
    await _pump(t, HomeScreen(onStart: () => n++));
    for (final text in [
      'Eye Manager',
      'Agudeza visual',
      'Refracción',
      'Visión del color',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    for (final text in [
      'no un diagnóstico',
      'no salen del teléfono',
      'minutos',
      'Protector ocular',
      'en todas las pruebas',
    ]) {
      expect(find.textContaining(text), findsOneWidget, reason: text);
    }
    await t.tap(find.text('Comenzar evaluación'));
    expect(n, 1);
  });

  testWidgets('InstructionView ejecuta la acción principal', (t) async {
    var n = 0;
    await _pump(
      t,
      InstructionView(
        title: 'Agudeza',
        step: FlowStep.acuity,
        illustration: const LandoltIllustration(),
        points: const ['Uno', 'Dos'],
        primaryLabel: 'Empezar',
        onPrimary: () => n++,
      ),
    );
    await t.tap(find.text('Empezar'));
    expect(n, 1);
  });

  // Hallazgo 3 (06/12/2026): en la Column con stretch de InstructionView el
  // logo ocupaba todo el ancho y tapaba el título y la lista.
  for (final size in const [Size(320, 568), Size(384, 853)]) {
    for (final scale in _scales) {
      testWidgets('BrandMark 72×72 en InstructionView $size x$scale', (
        t,
      ) async {
        await _pump(
          t,
          InstructionView(
            title: 'Antes de empezar',
            step: FlowStep.questionnaire,
            illustration: const BrandMark(),
            points: const ['Primer punto', 'Segundo punto'],
            primaryLabel: 'Empezar',
            onPrimary: _noop,
          ),
          size: size,
          scale: scale,
        );
        final paint = find.descendant(
          of: find.byType(BrandMark),
          matching: find.byType(CustomPaint),
        );
        final logo = t.getRect(paint);
        expect(logo.size, const Size.square(72));
        expect(logo.center.dx, closeTo(size.width / 2, 0.01));
        final title = t.getRect(find.text('Antes de empezar'));
        final first = t.getRect(find.text('Primer punto'));
        expect(logo.overlaps(title), isFalse, reason: '$logo $title');
        expect(logo.overlaps(first), isFalse, reason: '$logo $first');
        expect(logo.top, greaterThanOrEqualTo(title.bottom));
        expect(logo.bottom, lessThanOrEqualTo(first.top));
        expect(t.takeException(), isNull);
      });
    }
  }
}
