import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../color_vision/domain/color_profile.dart';
import '../../interpretation/domain/interpretation.dart';
import '../domain/report_text.dart';

export '../domain/report_text.dart' show snellen;

/// Estado del guardado de la sesión en el historial.
enum SaveState { notSaved, saving, saved, failed }

/// Resultado de la evaluación. [onRestart] se llama solo tras confirmar, tanto
/// desde "Nueva evaluación" como al salir o con el botón Atrás. Con
/// [fromHistory] el resultado ya está guardado: se cierra sin confirmar.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    super.key,
    required this.session,
    required this.onRestart,
    this.saveState = SaveState.notSaved,
    this.onSharePdf,
    this.fromHistory = false,
  });
  final SessionResult session;
  final VoidCallback onRestart;
  final SaveState saveState;

  /// Comparte el reporte en PDF; null oculta el botón.
  final Future<void> Function()? onSharePdf;
  final bool fromHistory;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _asking = false;

  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await widget.onSharePdf!();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('No se pudo generar el PDF.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _confirm() async {
    if (widget.fromHistory) return widget.onRestart();
    if (_asking) return;
    _asking = true;
    final discard = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _DiscardDialog(saved: widget.saveState == SaveState.saved),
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
          if (widget.onSharePdf != null) ...[
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              label: _sharing ? 'Generando PDF…' : 'Compartir reporte PDF',
              icon: Icons.picture_as_pdf_rounded,
              onPressed: _sharing ? null : _share,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          PrimaryButton(
            label: widget.fromHistory ? 'Volver' : 'Nueva evaluación',
            icon: widget.fromHistory
                ? Icons.arrow_back_rounded
                : Icons.refresh_rounded,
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
          Text('Fecha: ${formatDate(s.date)}', style: AppText.caption),
          const SizedBox(height: AppSpacing.md),
          _MainCard(i),
          const SizedBox(height: AppSpacing.md),
          _SaveBanner(widget.saveState),
          const SizedBox(height: AppSpacing.sm),
          _ReliabilityTile(i),
          for (final w in i.warnings) ...[
            const SizedBox(height: AppSpacing.sm),
            NoticeBanner(message: w, kind: StatusKind.warning),
          ],
          const _Section('Por ojo'),
          for (final e in Eye.values) ...[
            _EyeCard(i.eyes[e]!, s.acuity[e], s.refraction[e], i),
            const SizedBox(height: AppSpacing.md),
          ],
          if (i.interocularCenti case final d?) _InterocularCard(d, i),
          const _Section('Visión del color'),
          _ColorCard(s.color, i),
          const _Section('Síntomas al usar pantallas'),
          _SymptomsCard(s.questionnaire),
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
    final reasons = recommendationReasons(i);
    final notes = i.valid ? recommendationNotes(i) : const <String>[];
    return ResultCard(
      title: 'Recomendación',
      kind: kind,
      headline: i.headline,
      statusLabel: status,
      detail: detail,
      child: i.valid && (reasons.isNotEmpty || notes.isNotEmpty)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final r in reasons) _Bullet(r),
                for (final n in notes) _Bullet('Nota. $n'),
              ],
            )
          : null,
    );
  }
}

const _invalidHeadline = 'Medición informativa, no válida';

/// Clasificación de una sesión no válida: solo en modo demo y como ejemplo.
String? _example(Interpretation i, String text) => i.showsClassification
    ? 'Ejemplo del clasificador: ${lowerFirst(text)}.'
    : null;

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
        : f.borderlineNote
        ? (StatusKind.ok, 'Sin hallazgos')
        : (StatusKind.ok, 'Normal');
    final signs = valid ? signsText(f) : null;
    return ResultCard(
      title: f.eye.label,
      icon: Icons.visibility_rounded,
      kind: kind,
      headline: valid || a == null ? eyeHeadline(f) : _invalidHeadline,
      statusLabel: status,
      detail: !valid
          ? (a == null ? null : _example(interpretation, eyeHeadline(f)))
          : f.borderlineNote
          ? borderlineNote(f)
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (a != null) ...[
            LogMarScale(centi: a.logMarCenti, neutral: !valid),
            const SizedBox(height: AppSpacing.md),
            _Datum('Equivalente Snellen', snellen(a.logMarCenti)),
          ],
          if (f.contrast != ContrastStatus.notMeasured) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              header: true,
              child: Text('Sensibilidad al contraste', style: AppText.label),
            ),
            _Datum('logCS', contrastValue(f)),
            if (valid) _Datum('Resultado', contrastHeadline(f)),
            Text(contrastReference, style: AppText.caption),
          ],
          // Dial y duocromática: solo sesiones anteriores a la fase 3.
          if (r != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              header: true,
              child: Text('Datos orientativos', style: AppText.label),
            ),
            Text('No cambian la recomendación.', style: AppText.caption),
            const SizedBox(height: AppSpacing.sm),
            _Datum('Dial de líneas', dialText(r)),
            _Datum(duochromeLabel, duochromeText(r)),
            if (signs != null) Text(signs, style: AppText.caption),
          ],
        ],
      ),
    );
  }
}

class _SymptomsCard extends StatelessWidget {
  const _SymptomsCard(this.q);
  final QuestionnaireResult? q;

  @override
  Widget build(BuildContext context) {
    final q = this.q;
    if (q == null) {
      return const ResultCard(
        title: 'Cuestionario CVS-Q',
        icon: Icons.chat_bubble_outline_rounded,
        kind: StatusKind.neutral,
        headline: 'No realizado',
        statusLabel: 'Sin dato',
      );
    }
    return ResultCard(
      title: 'Cuestionario CVS-Q',
      icon: Icons.chat_bubble_outline_rounded,
      // Solo da consejos: nunca cambia la recomendación.
      kind: q.positive ? StatusKind.info : StatusKind.ok,
      headline: cvsqHeadline(q),
      statusLabel: q.positive ? 'Consejos' : 'Sin molestias frecuentes',
      detail: cvsqScoreText(q),
      child: q.positive
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final a in cvsqAdvice) _Bullet(a)],
            )
          : null,
    );
  }
}

class _ColorCard extends StatelessWidget {
  const _ColorCard(this.result, this.interpretation);
  final ColorResult? result;
  final Interpretation interpretation;

  @override
  Widget build(BuildContext context) {
    final f = interpretation.color;
    final r = result;
    final valid = interpretation.valid;
    final p = r == null ? null : colorProfileOf(r);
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
            ColorOutcome.redGreenSuspect || ColorOutcome.tritanSuspect => (
              StatusKind.warning,
              'Conviene revisarlo',
            ),
          };
    return ResultCard(
      title: 'Láminas de color',
      icon: Icons.palette_rounded,
      kind: kind,
      headline: valid ? colorHeadline(f) : _invalidHeadline,
      statusLabel: status,
      detail: valid
          ? null
          : _example(
              interpretation,
              [
                colorHeadline(f),
                if (f.type case final type?) lowerFirst(typeLabel(type)),
                if (f.severity case final s?) lowerFirst(severityLabel(s)),
              ].join('; '),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScoreScale(score: r.correct, total: r.total, neutral: !valid),
          if (p != null) ...[
            if (valid) ...[
              const SizedBox(height: AppSpacing.md),
              Text(colorProfileSummary(p)),
            ],
            const SizedBox(height: AppSpacing.md),
            _ProfileBars(p),
            if (valid && p.reliable && p.type != ColorProfileType.none) ...[
              const SizedBox(height: AppSpacing.md),
              _Datum('Confianza del tipo', confidenceLabel(p.confidence)),
            ],
          ] else if (f.type case final type? when valid) ...[
            const SizedBox(height: AppSpacing.md),
            _Datum('Tipo orientativo', typeLabel(type)),
          ],
          if (f.severity case final s? when valid && p == null) ...[
            const SizedBox(height: AppSpacing.md),
            _Datum('Grado orientativo', severityLabel(s)),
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

/// Índice de error por eje (0 a 100). El número va siempre escrito: el
/// estado no depende solo del color de la barra.
class _ProfileBars extends StatelessWidget {
  const _ProfileBars(this.profile);
  final ColorProfile profile;

  static const _axes = {
    PlateAxis.protan: 'Rojo (protán)',
    PlateAxis.deutan: 'Verde (deután)',
    PlateAxis.tritan: 'Azul-amarillo (tritán)',
  };

  /// Número y estado en texto: no depende del color de la barra.
  static String _status(int value, PlateAxis a) {
    final cut = a == PlateAxis.tritan
        ? ColorProfileRules.tritanIndex
        : ColorProfileRules.deficitIndex;
    return '$value · ${value >= cut ? 'alto' : 'normal'}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Índice de error por eje (0 a 100)',
          style: theme.textTheme.labelLarge,
        ),
        for (final MapEntry(key: a, value: label) in _axes.entries)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Semantics(
              label:
                  '$label: índice ${profile.errorIndex[a] ?? 0} de 100, '
                  '${_status(profile.errorIndex[a] ?? 0, a)}',
              excludeSemantics: true,
              child: Row(
                children: [
                  Expanded(flex: 5, child: Text(label)),
                  Expanded(
                    flex: 4,
                    child: LinearProgressIndicator(
                      value: (profile.errorIndex[a] ?? 0) / 100,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 3,
                    child: Text(
                      _status(profile.errorIndex[a] ?? 0, a),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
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
    // Luz desactivada (07/12/2026): solo las sesiones antiguas la tienen.
    if (c?.lux != null)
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

class _SaveBanner extends StatelessWidget {
  const _SaveBanner(this.state);
  final SaveState state;

  @override
  Widget build(BuildContext context) => switch (state) {
    SaveState.notSaved => const NoticeBanner(
      message:
          'Este resultado no se guarda: se pierde al cerrar la app o al '
          'empezar otra evaluación.',
    ),
    SaveState.saving => const NoticeBanner(
      message: 'Guardando el resultado en el historial…',
    ),
    SaveState.saved => const NoticeBanner(
      kind: StatusKind.ok,
      icon: Icons.save_rounded,
      message:
          'Guardado en el historial de este teléfono con el código anónimo.',
    ),
    SaveState.failed => const NoticeBanner(
      kind: StatusKind.error,
      message:
          'No se pudo guardar el resultado. Puedes compartir el PDF antes de '
          'salir.',
    ),
  };
}

class _ReliabilityTile extends StatelessWidget {
  const _ReliabilityTile(this.i);
  final Interpretation i;

  @override
  Widget build(BuildContext context) {
    final kind = switch (i.reliability) {
      Reliability.high => StatusKind.ok,
      Reliability.medium => StatusKind.info,
      Reliability.low => StatusKind.warning,
    };
    return ConditionTile(
      icon: Icons.verified_rounded,
      title: 'Confiabilidad de las respuestas',
      value: i.reliability.label,
      kind: kind,
      statusLabel: i.reliability.label,
      hint:
          'Según pausas por distancia, rostro perdido y láminas sin '
          'respuesta.',
    );
  }
}

class _InterocularCard extends StatelessWidget {
  const _InterocularCard(this.centi, this.i);
  final int centi;
  final Interpretation i;

  @override
  Widget build(BuildContext context) {
    final (kind, status) = !i.valid
        ? (StatusKind.neutral, 'Dato no válido')
        : i.interocularReferral
        ? (StatusKind.warning, 'Conviene revisarlo')
        : (StatusKind.ok, 'Normal');
    return ResultCard(
      title: 'Diferencia entre ojos',
      icon: Icons.compare_arrows_rounded,
      kind: kind,
      headline: '${logMar(centi)} LogMAR',
      statusLabel: status,
      detail: 'Se deriva con 0,2 LogMAR o más (dos líneas).',
    );
  }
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
  const _DiscardDialog({required this.saved});
  final bool saved;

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
            Text(
              saved
                  ? 'El resultado quedó guardado en el historial. Si '
                        'continúas, volverás a empezar.'
                  : 'Este resultado no se guarda. Si continúas, se perderá y '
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
