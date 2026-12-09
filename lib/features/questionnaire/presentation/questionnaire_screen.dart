import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/cvsq.dart';

/// Preguntas previas (edad y lentes) y CVS-Q: una pregunta por pantalla. Al
/// tocar una opción se avanza solo; «Anterior» y «Siguiente» siempre están a
/// la vista para revisar o cambiar una respuesta. No usa la cámara.
class QuestionnaireScreen extends StatefulWidget {
  const QuestionnaireScreen({
    super.key,
    required this.onDone,
    required this.onExit,
  });
  final ValueChanged<QuestionnaireResult> onDone;
  final VoidCallback onExit;

  /// Tiempo en que se ve la opción elegida antes de avanzar. Mientras, se
  /// ignoran los toques: un toque doble no responde la pregunta siguiente.
  static const advance = Duration(milliseconds: 300);

  static const backLabel = 'Anterior';
  static const nextLabel = 'Siguiente';

  @override
  State<QuestionnaireScreen> createState() => _QuestionnaireScreenState();
}

enum _Page { intro, age, wears, wearing, frequency, intensity }

/// Cada síntoma del CVS-Q como se lee dentro de la pregunta «¿Con qué
/// frecuencia notas…?». El nombre del ítem (cvsqItems) se muestra aparte.
const _symptomPhrases = [
  'ardor en los ojos',
  'picor en los ojos',
  'la sensación de tener algo dentro del ojo',
  'lagrimeo',
  'que parpadeas demasiado',
  'los ojos enrojecidos',
  'dolor en los ojos',
  'los párpados pesados',
  'los ojos secos',
  'la vista borrosa',
  'que ves doble',
  'dificultad para enfocar de cerca',
  'más molestia con la luz de lo normal',
  'halos de colores alrededor de los objetos',
  'que ves peor',
  'dolor de cabeza',
];

class _QuestionnaireScreenState extends State<QuestionnaireScreen> {
  AgeRange? _age;
  bool? _wears;
  bool? _wearing;
  final _frequency = List<CvsqFrequency?>.filled(cvsqItems.length, null);
  final _intensity = List<CvsqIntensity?>.filled(cvsqItems.length, null);

  /// Página actual: 0 = intro, luego las preguntas en orden.
  var _index = 0;
  Timer? _timer;
  bool _done = false;

  /// Páginas. La de lentes puestos solo si usa lentes; la de intensidad solo
  /// si la frecuencia no es «Nunca».
  List<(_Page, int)> get _pages => [
    (_Page.intro, 0),
    (_Page.age, 0),
    (_Page.wears, 0),
    // Mientras no responda, cuenta la pregunta: el total solo puede bajar.
    if (_wears ?? true) (_Page.wearing, 0),
    for (var i = 0; i < cvsqItems.length; i++) ...[
      (_Page.frequency, i),
      if (_frequency[i] != CvsqFrequency.never) (_Page.intensity, i),
    ],
  ];

  /// Preguntas numeradas: la intensidad es la segunda parte de su síntoma.
  int get _questions => 2 + (_wears ?? true ? 1 : 0) + cvsqItems.length;

  int get _questionNumber {
    final pages = _pages;
    var n = 0;
    for (var k = 1; k <= _index; k++) {
      if (pages[k].$1 != _Page.intensity) n++;
    }
    return n;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _busy => _timer != null || _done;

  /// ¿La página actual ya tiene respuesta?
  bool get _answered {
    final (page, i) = _pages[_index];
    return switch (page) {
      _Page.intro => true,
      _Page.age => _age != null,
      _Page.wears => _wears != null,
      _Page.wearing => _wearing != null,
      _Page.frequency => _frequency[i] != null,
      _Page.intensity => _intensity[i] != null,
    };
  }

  /// Registra una respuesta y pasa a la siguiente pregunta tras mostrar la
  /// elección.
  void _answer(VoidCallback record) {
    if (_busy) return;
    hapticTap();
    setState(record);
    _timer = Timer(QuestionnaireScreen.advance, () {
      _timer = null;
      if (!mounted) return;
      setState(_next);
    });
  }

  void _forward() {
    if (_busy || !_answered) return;
    setState(_next);
  }

  void _next() {
    if (_index < _pages.length - 1) {
      _index++;
      return;
    }
    _done = true;
    widget.onDone(
      questionnaireResult(
        ageRange: _age!,
        wearsCorrection: _wears!,
        correctionOn: _wearing,
        answers: [
          for (var i = 0; i < cvsqItems.length; i++)
            (frequency: _frequency[i]!, intensity: _intensity[i]),
        ],
      ),
    );
  }

  void _back() {
    if (_busy || _index == 0) return;
    setState(() => _index--);
  }

  @override
  Widget build(BuildContext context) {
    final (page, item) = _pages[_index];
    return switch (page) {
      _Page.intro => InstructionView(
        title: 'Antes de empezar',
        step: FlowStep.questionnaire,
        illustration: const BrandMark(),
        points: [
          'Responderás $_questions preguntas cortas: tu edad, si usas '
              'lentes y si sientes molestias en los ojos al usar pantallas. '
              'Toma unos 2 minutos.',
          'Toca la opción que mejor te describa: la app pasará a la '
              'siguiente pregunta.',
          'Con «Anterior» vuelves a la pregunta de antes para revisarla o '
              'cambiarla. Con «Siguiente» avanzas sin cambiarla.',
          'No hay respuestas buenas ni malas, y no se guarda tu nombre.',
        ],
        primaryLabel: 'Empezar',
        primaryIcon: Icons.arrow_forward_rounded,
        onPrimary: () {
          if (_busy) return;
          setState(() => _index = 1);
        },
        onExit: widget.onExit,
      ),
      _Page.age => _question(
        title: '¿Cuántos años tienes?',
        options: [
          for (final a in AgeRange.values)
            ChoiceTile(
              label: a.label,
              selected: _age == a,
              onTap: () => _answer(() => _age = a),
            ),
        ],
      ),
      _Page.wears => _question(
        title: '¿Usas lentes o lentes de contacto?',
        hint: 'Cuenta cualquier tipo: para ver de lejos, de cerca o ambos.',
        options: [
          for (final (v, label) in [(true, 'Sí'), (false, 'No')])
            ChoiceTile(
              label: label,
              selected: _wears == v,
              onTap: () => _answer(() {
                _wears = v;
                if (!v) _wearing = null;
              }),
            ),
        ],
      ),
      _Page.wearing => _question(
        title: '¿Los llevas puestos ahora?',
        hint:
            'Para las pruebas, usa los lentes con los que ves de cerca y no '
            'te los quites hasta terminar.',
        options: [
          for (final (v, label) in [(true, 'Sí'), (false, 'No')])
            ChoiceTile(
              label: label,
              selected: _wearing == v,
              onTap: () => _answer(() => _wearing = v),
            ),
        ],
      ),
      _Page.frequency => _question(
        symptom: item,
        title: '¿Con qué frecuencia notas ${_symptomPhrases[item]}?',
        options: [
          for (final o in CvsqFrequency.values)
            ChoiceTile(
              label: o.label,
              subtitle: o.hint,
              selected: _frequency[item] == o,
              onTap: () => _answer(() {
                _frequency[item] = o;
                if (o == CvsqFrequency.never) _intensity[item] = null;
              }),
            ),
        ],
      ),
      _Page.intensity => _question(
        symptom: item,
        part2: true,
        title: 'Cuando lo notas, ¿qué tan fuerte es?',
        hint: 'Sobre ${_symptomPhrases[item]}.',
        options: [
          for (final o in CvsqIntensity.values)
            ChoiceTile(
              label: o.label,
              selected: _intensity[item] == o,
              onTap: () => _answer(() => _intensity[item] = o),
            ),
        ],
      ),
    };
  }

  Widget _question({
    required String title,
    required List<Widget> options,
    String? hint,
    int? symptom,
    bool part2 = false,
  }) {
    final n = _questionNumber;
    return FlowScaffold(
      title: title,
      step: FlowStep.questionnaire,
      onExit: widget.onExit,
      onBack: _back,
      // Los dos botones caben en una línea aun con letra grande.
      footer: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: SecondaryButton(
                label: QuestionnaireScreen.backLabel,
                icon: Icons.arrow_back_rounded,
                onPressed: _back,
              ),
            ),
            Expanded(
              child: PrimaryButton(
                label: QuestionnaireScreen.nextLabel,
                icon: Icons.arrow_forward_rounded,
                onPressed: _answered && !_busy ? _forward : null,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Semantics(
            label:
                'Pregunta $n de $_questions${part2 ? ', segunda parte' : ''}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pregunta $n de $_questions${part2 ? ' · parte 2 de 2' : ''}',
                  style: AppText.label.copyWith(color: AppColors.teal),
                ),
                const SizedBox(height: AppSpacing.xs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    value: n / _questions,
                    minHeight: 6,
                    color: AppColors.teal,
                    backgroundColor: AppColors.divider,
                  ),
                ),
              ],
            ),
          ),
          if (symptom != null)
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.tealSoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mientras usas la computadora, la tablet o el celular',
                    style: AppText.bodyMuted,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Molestia: ${cvsqItems[symptom]}',
                    style: AppText.heading,
                  ),
                ],
              ),
            ),
          if (hint != null) Text(hint, style: AppText.bodyMuted),
          const SizedBox(height: AppSpacing.xs),
          ...options,
        ],
      ),
    );
  }
}
