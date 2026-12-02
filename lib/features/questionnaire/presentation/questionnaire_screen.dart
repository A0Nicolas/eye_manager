import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/cvsq.dart';

/// Preguntas previas (edad y lentes) y CVS-Q: una pregunta por pantalla, con
/// avance automático y "Atrás". No usa la cámara.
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

  @override
  State<QuestionnaireScreen> createState() => _QuestionnaireScreenState();
}

enum _Page { intro, age, wears, wearing, symptom }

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

  /// Páginas, sin la de lentes puestos si no usa lentes. La de lentes
  /// puestos va justo después de «¿Usas lentes?»: solo se alcanza con «Sí».
  List<(_Page, int)> get _pages => [
    (_Page.intro, 0),
    (_Page.age, 0),
    (_Page.wears, 0),
    // Mientras no responda, cuenta la pregunta: el total solo puede bajar.
    if (_wears ?? true) (_Page.wearing, 0),
    for (var i = 0; i < cvsqItems.length; i++) (_Page.symptom, i),
  ];

  int get _questions => _pages.length - 1;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  bool get _busy => _timer != null || _done;

  /// Registra una respuesta y, si [advance], pasa a la siguiente pregunta
  /// tras mostrar la elección.
  void _answer(VoidCallback record, {bool advance = true}) {
    if (_busy) return;
    hapticTap();
    setState(record);
    _timer = Timer(QuestionnaireScreen.advance, () {
      _timer = null;
      if (!mounted) return;
      if (advance) _next();
      setState(() {});
    });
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
        points: const [
          'Responde unas preguntas sobre ti y sobre molestias en los ojos al '
              'usar pantallas. Toma unos 2 minutos.',
          'Toca una opción y pasarás a la siguiente pregunta. Puedes volver '
              'atrás para cambiarla.',
          'No hay respuestas buenas ni malas, y no se guarda tu nombre.',
        ],
        primaryLabel: 'Empezar',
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
        hint: 'Para las pruebas, usa los que usas para ver de cerca.',
        options: [
          for (final (v, label) in [(true, 'Sí'), (false, 'No')])
            ChoiceTile(
              label: label,
              selected: _wearing == v,
              onTap: () => _answer(() => _wearing = v),
            ),
        ],
      ),
      _Page.symptom => _symptom(item),
    };
  }

  Widget _symptom(int i) {
    final f = _frequency[i];
    final askIntensity = f != null && f != CvsqFrequency.never;
    return _question(
      lead: 'Mientras usas la computadora, la tablet o el celular',
      title: cvsqItems[i],
      options: [
        Text('¿Con qué frecuencia?', style: AppText.label),
        for (final o in CvsqFrequency.values)
          ChoiceTile(
            label: o.label,
            subtitle: o.hint,
            selected: f == o,
            onTap: () => _answer(() {
              _frequency[i] = o;
              if (o == CvsqFrequency.never) _intensity[i] = null;
            }, advance: o == CvsqFrequency.never),
          ),
        if (askIntensity) ...[
          const SizedBox(height: AppSpacing.sm),
          Text('¿Con qué intensidad?', style: AppText.label),
          for (final o in CvsqIntensity.values)
            ChoiceTile(
              label: o.label,
              selected: _intensity[i] == o,
              onTap: () => _answer(() => _intensity[i] = o),
            ),
        ],
      ],
    );
  }

  Widget _question({
    required String title,
    required List<Widget> options,
    String? lead,
    String? hint,
  }) => FlowScaffold(
    title: title,
    step: FlowStep.questionnaire,
    onExit: widget.onExit,
    footer: SecondaryButton(
      label: 'Atrás',
      icon: Icons.arrow_back_rounded,
      onPressed: _back,
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text('Pregunta $_index de $_questions', style: AppText.caption),
        if (lead != null) Text(lead, style: AppText.body),
        if (hint != null) Text(hint, style: AppText.caption),
        const SizedBox(height: AppSpacing.xs),
        ...options,
      ],
    ),
  );
}
