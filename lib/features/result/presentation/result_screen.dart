import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../acuity/domain/acuity.dart' as acuity_domain;
import '../../interpretation/domain/interpretation.dart';

/// Equivalente Snellen normalizado de una agudeza en décimas.
String snellen(int? tenths) =>
    tenths == null ? 'peor que 20/200' : acuity_domain.snellen(tenths);

/// Resultado de la evaluación. [onRestart] se llama solo tras confirmar, tanto
/// desde "Nueva evaluación" como al salir o con el botón Atrás.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.session,
    required this.onRestart,
  });
  final SessionResult session;
  final VoidCallback onRestart;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _asking = false;

  Future<void> _confirm() async {
    if (_asking) return;
    _asking = true;
    final discard = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DiscardDialog(),
    );
    _asking = false;
    if (mounted && discard == true) widget.onRestart();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final i = interpret(s);
    return FlowScaffold(
      title: 'Tu resultado',
      step: FlowStep.result,
      onExit: _confirm,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'No es un diagnóstico ni reemplaza al optómetra u oftalmólogo.',
            style: AppText.caption,
          ),
          const SizedBox(height: AppSpacing.sm),
          PrimaryButton(
            label: 'Nueva evaluación',
            icon: Icons.refresh_rounded,
            onPressed: _confirm,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!i.valid) ...[
            _InvalidStrip(i.invalidReasons),
            const SizedBox(height: AppSpacing.md),
          ],
          Text('Código anónimo: ${s.code}', style: AppText.label),
          Text('Fecha: ${_date(s.date)}', style: AppText.caption),
          const SizedBox(height: AppSpacing.md),
          _MainCard(i),
          const SizedBox(height: AppSpacing.md),
          const NoticeBanner(
            message:
                'Este resultado no se guarda: se pierde al cerrar la app o '
                'al empezar otra evaluación.',
          ),
          for (final w in i.warnings) ...[
            const SizedBox(height: AppSpacing.sm),
            NoticeBanner(message: w, kind: StatusKind.warning),
          ],
          const _Section('Por ojo'),
          for (final e in Eye.values) ...[
            _EyeCard(i.eyes[e]!, s.acuity[e], s.refraction[e], i),
            const SizedBox(height: AppSpacing.md),
          ],
          const _Section('Visión del color'),
          _ColorCard(s.color, i),
          const _Section('Condiciones de la prueba'),
          ..._conditions(s.calibration),
          const _Section('Limitaciones'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final l in i.limitations) _Bullet(l)],
            ),
          ),
        ],
      ),
    );
  }
}

String _two(int n) => '$n'.padLeft(2, '0');

String _date(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:'
    '${_two(d.minute)}';

class _InvalidStrip extends StatelessWidget {
  const _InvalidStrip(this.reasons);
  final List<InvalidReason> reasons;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: AppCard(
      color: AppColors.error,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(StatusKind.error.icon, color: AppColors.onDark),
              Text(
                'NO VÁLIDO',
                style: AppText.title.copyWith(color: AppColors.onDark),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final r in reasons) _Bullet(r.message, color: AppColors.onDark),
        ],
      ),
    ),
  );
}

class _MainCard extends StatelessWidget {
  const _MainCard(this.i);
  final Interpretation i;

  @override
  Widget build(BuildContext context) {
    final (kind, status, detail) = !i.valid
        ? (
            StatusKind.neutral,
            'Repetir',
            'Repite la evaluación con las condiciones correctas. Las '
                'mediciones de abajo son solo informativas. Si notas '
                'dificultades para ver, consulta a un optómetra u '
                'oftalmólogo.',
          )
        : switch (i.recommendation) {
            Recommendation.refer => (
              StatusKind.warning,
              'Derivar',
              'Hay señales que conviene que revise un optómetra u '
                  'oftalmólogo. Solo un examen completo puede confirmar si '
                  'hay algo que corregir.',
            ),
            Recommendation.repeat => (
              StatusKind.info,
              'Repetir',
              'Alguna respuesta no fue concluyente. Descansa unos minutos y '
                  'repite la evaluación. Si se mantiene, consulta a un '
                  'profesional.',
            ),
            Recommendation.noFindings => (
              StatusKind.ok,
              'Sin señales',
              'No se encontraron señales en estas pruebas. Esto no descarta '
                  'un problema visual: si notas molestias, consulta a un '
                  'profesional.',
            ),
          };
    final reasons = [
      for (final e in i.eyes.values)
        if (e.needsReferral || e.isolated)
          '${e.eye.label}: ${_lowerFirst(_eyeHeadline(e))}',
      if (i.color case final c? when c.outcome != ColorOutcome.normal)
        'Color: ${_lowerFirst(_colorHeadline(c))}',
    ];
    return ResultCard(
      title: 'Recomendación',
      kind: kind,
      headline: i.headline,
      statusLabel: status,
      detail: detail,
      child: i.valid && reasons.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final r in reasons) _Bullet(r)],
            )
          : null,
    );
  }
}

const _invalidHeadline = 'Medición informativa, no válida';

/// Clasificación de una sesión no válida: solo en modo demo y como ejemplo.
String? _example(Interpretation i, String text) => i.showsClassification
    ? 'Ejemplo del clasificador: ${_lowerFirst(text)}.'
    : null;

String _lowerFirst(String s) => s[0].toLowerCase() + s.substring(1);

String _eyeHeadline(EyeFindings f) {
  if (f.suspicions.isNotEmpty) {
    return 'Sospecha de ${f.suspicions.map((s) => s.label).join(' y ')}';
  }
  if (f.causeUndetermined) return 'Agudeza reducida, causa no determinada';
  if (f.isolated) return 'Hallazgo aislado con agudeza normal';
  return switch (f.acuity) {
    AcuityStatus.notMeasured => 'Agudeza no medida',
    AcuityStatus.normal => 'Agudeza normal',
    AcuityStatus.reduced => 'Agudeza reducida',
  };
}

class _EyeCard extends StatelessWidget {
  const _EyeCard(
    this.findings,
    this.acuity,
    this.refraction,
    this.interpretation,
  );
  final EyeFindings findings;
  final AcuityResult? acuity;
  final RefractionResult? refraction;
  final Interpretation interpretation;

  @override
  Widget build(BuildContext context) {
    final f = findings;
    final a = acuity;
    final r = refraction;
    final valid = interpretation.valid;
    final (kind, status) = !valid
        ? (StatusKind.neutral, 'Dato no válido')
        : f.needsReferral
        ? (StatusKind.warning, 'Conviene revisarlo')
        : f.isolated
        ? (StatusKind.info, 'Conviene repetir')
        : (StatusKind.ok, 'Normal');
    return ResultCard(
      title: f.eye.label,
      icon: Icons.visibility_rounded,
      kind: kind,
      headline: valid || a == null ? _eyeHeadline(f) : _invalidHeadline,
      statusLabel: status,
      detail: !valid
          ? (a == null ? null : _example(interpretation, _eyeHeadline(f)))
          : f.isolated
          ? 'Una prueba de refracción mostró una señal, pero la agudeza es '
                'normal.'
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (a != null) ...[
            LogMarScale(tenths: a.logMarTenths, neutral: !valid),
            const SizedBox(height: AppSpacing.md),
            _Datum('Equivalente Snellen', snellen(a.logMarTenths)),
          ],
          _Datum('Dial astigmático', switch (r) {
            null => 'No realizada',
            RefractionResult(dialClockHour: null) => 'Todas las líneas iguales',
            RefractionResult(dialClockHour: 6) => 'Más nítida: línea 12–6',
            RefractionResult(:final dialClockHour?) =>
              'Más nítida: línea $dialClockHour–${dialClockHour + 6}',
          }),
          _Datum('Prueba duocromática', switch (r?.duochrome) {
            null => 'No realizada',
            DuochromeAnswer.red => 'Más nítido en rojo',
            DuochromeAnswer.green => 'Más nítido en verde',
            DuochromeAnswer.equal => 'Igual en ambos',
          }),
        ],
      ),
    );
  }
}

String _colorHeadline(ColorFindings c) => switch (c.outcome) {
  ColorOutcome.normal => 'Visión del color normal',
  ColorOutcome.repeat => 'Conviene repetir la prueba de color',
  ColorOutcome.redGreenSuspect => 'Sospecha de dificultad rojo-verde',
};

String _typeLabel(ColorType t) => switch (t) {
  ColorType.protan => 'Sospecha de tipo protán',
  ColorType.deutan => 'Sospecha de tipo deután',
  ColorType.undetermined => 'Tipo no determinado',
};

class _ColorCard extends StatelessWidget {
  const _ColorCard(this.result, this.interpretation);
  final ColorResult? result;
  final Interpretation interpretation;

  @override
  Widget build(BuildContext context) {
    final f = interpretation.color;
    final r = result;
    final valid = interpretation.valid;
    if (f == null || r == null) {
      return const ResultCard(
        title: 'Láminas de color',
        icon: Icons.palette_rounded,
        kind: StatusKind.neutral,
        headline: 'Prueba no realizada',
      );
    }
    final (kind, status) = !valid
        ? (StatusKind.neutral, 'Dato no válido')
        : switch (f.outcome) {
            ColorOutcome.normal => (StatusKind.ok, 'Normal'),
            ColorOutcome.repeat => (StatusKind.info, 'Conviene repetir'),
            ColorOutcome.redGreenSuspect => (
              StatusKind.warning,
              'Conviene revisarlo',
            ),
          };
    return ResultCard(
      title: 'Láminas de color',
      icon: Icons.palette_rounded,
      kind: kind,
      headline: valid ? _colorHeadline(f) : _invalidHeadline,
      statusLabel: status,
      detail: valid
          ? null
          : _example(
              interpretation,
              [
                _colorHeadline(f),
                if (f.type case final type?) _lowerFirst(_typeLabel(type)),
              ].join('; '),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScoreScale(score: r.correct, total: r.total, neutral: !valid),
          if (f.type case final type? when valid) ...[
            const SizedBox(height: AppSpacing.md),
            _Datum('Tipo orientativo', _typeLabel(type)),
          ],
          if (r.timeouts > 0) ...[
            const SizedBox(height: AppSpacing.md),
            _Datum('Sin respuesta a tiempo', '${r.timeouts}'),
          ],
        ],
      ),
    );
  }
}

List<Widget> _conditions(CalibrationResult? c) {
  Widget tile(
    IconData icon,
    String title,
    double? value,
    String Function(double) format,
    bool Function(double) ok,
    String expected,
  ) {
    final (kind, status) = value == null
        ? (StatusKind.neutral, 'No medida')
        : ok(value)
        ? (StatusKind.ok, 'Cumple')
        : (StatusKind.error, 'No cumple');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ConditionTile(
        icon: icon,
        title: title,
        value: value == null ? 'Sin dato' : format(value),
        kind: kind,
        statusLabel: status,
        hint: 'Esperado: $expected',
      ),
    );
  }

  const minCm = Protocol.targetDistanceCm - Protocol.distanceToleranceCm;
  const maxCm = Protocol.targetDistanceCm + Protocol.distanceToleranceCm;
  return [
    tile(
      Icons.straighten_rounded,
      'Distancia',
      c?.distanceCm,
      (v) => '${Protocol.shownCm(v, 1)} cm',
      Protocol.distanceOk,
      '${minCm.round()} a ${maxCm.round()} cm',
    ),
    tile(
      Icons.light_mode_rounded,
      'Luz ambiental',
      c?.lux,
      (v) => '${Protocol.shownLux(v, 1)} lx',
      Protocol.luxOk,
      '${Protocol.minLux.round()} a ${Protocol.maxLux.round()} lx',
    ),
    tile(
      Icons.brightness_7_rounded,
      'Brillo solicitado',
      c?.brightness,
      (v) =>
          '${Protocol.shown(v * 100, Protocol.minBrightness * 100, 100, 1)} %',
      Protocol.brightnessOk,
      'al menos ${(Protocol.minBrightness * 100).round()} %',
    ),
  ];
}

class _Section extends StatelessWidget {
  const _Section(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
    child: Semantics(header: true, child: Text(text, style: AppText.heading)),
  );
}

class _Datum extends StatelessWidget {
  const _Datum(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption),
          Text(value, style: AppText.label),
        ],
      ),
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.color = AppColors.ink});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = AppText.body.copyWith(color: color);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text('•', style: style)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog();

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    // Un segundo toque durante el cierre no debe cerrar también el resultado.
    void close(bool discard) {
      if (route?.isCurrent ?? false) Navigator.of(context).pop(discard);
    }

    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: const Text('¿Salir del resultado?', style: AppText.title),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Este resultado no se guarda. Si continúas, se perderá y '
              'volverás a empezar.',
              style: AppText.bodyMuted,
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              label: 'Seguir viendo',
              onPressed: () => close(false),
            ),
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              label: 'Descartar y empezar',
              onPressed: () => close(true),
            ),
          ],
        ),
      ),
    );
  }
}
