import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'buttons.dart';
import 'surfaces.dart';
import 'theme.dart';
import 'tokens.dart';

/// Pasos de la evaluación, en orden.
enum FlowStep {
  questionnaire('Preguntas'),
  calibration('Calibración'),
  acuity('Agudeza'),
  contrast('Contraste'),
  color('Color'),
  result('Resultado');

  const FlowStep(this.label);
  final String label;

  /// Número de paso, desde 1.
  int get number => index + 1;
}

/// Progreso del flujo. [current] empieza en 1.
class FlowProgress extends StatelessWidget {
  const FlowProgress({
    super.key,
    required this.current,
    required this.total,
    required this.label,
  });
  final int current;
  final int total;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Paso $current de $total: $label',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: 'Paso $current de $total  ',
            style: AppText.caption,
            children: [
              TextSpan(
                text: label,
                style: AppText.label.copyWith(color: AppColors.teal),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            for (var i = 1; i <= total; i++) ...[
              if (i > 1) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: i <= current ? AppColors.teal : AppColors.divider,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

/// Botón Atrás del sistema = salir. Navigator.pop por código no se bloquea.
class _ExitScope extends StatelessWidget {
  const _ExitScope({required this.onExit, required this.child});
  final VoidCallback? onExit;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: onExit == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) onExit?.call();
    },
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: lightOverlay,
      child: child,
    ),
  );
}

class _ExitButton extends StatelessWidget {
  const _ExitButton(this.onExit, {this.color = AppColors.ink});
  final VoidCallback onExit;
  final Color color;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onExit,
    tooltip: 'Salir de la evaluación',
    icon: const Icon(Icons.close_rounded),
    color: color,
    constraints: const BoxConstraints(
      minWidth: AppSpacing.touch,
      minHeight: AppSpacing.touch,
    ),
  );
}

/// Andamio de las pantallas del flujo. [onExit] recibe también el botón Atrás;
/// si es null no hay botón de salida.
class FlowScaffold extends StatelessWidget {
  const FlowScaffold({
    super.key,
    required this.title,
    required this.step,
    required this.body,
    this.footer,
    this.onExit,
    this.onBack,
  });
  final String title;
  final FlowStep step;
  final Widget body;
  final Widget? footer;
  final VoidCallback? onExit;

  /// Si no es null, muestra una flecha «Atrás» arriba a la izquierda.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => _ExitScope(
    onExit: onExit,
    child: Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 4, 12, 8, 8),
                child: Row(
                  children: [
                    if (onBack != null)
                      IconButton(
                        onPressed: onBack,
                        tooltip: 'Pregunta anterior',
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: AppColors.ink,
                        constraints: const BoxConstraints(
                          minWidth: AppSpacing.touch,
                          minHeight: AppSpacing.touch,
                        ),
                      ),
                    Expanded(
                      child: FlowProgress(
                        current: step.number,
                        total: FlowStep.values.length,
                        label: step.label,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    if (onExit != null)
                      _ExitButton(onExit!)
                    else
                      const SizedBox(width: 12, height: AppSpacing.touch),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SafeArea(
                top: false,
                bottom: footer == null,
                child: SizedBox(
                  width: double.infinity,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(title, style: AppText.title),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        body,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (footer != null)
              ActionFooter(maxHeight: box.maxHeight * 0.5, child: footer!),
          ],
        ),
      ),
    ),
  );
}

/// Zona de acción fija al pie; hace scroll si supera [maxHeight].
class ActionFooter extends StatelessWidget {
  const ActionFooter({super.key, required this.child, required this.maxHeight});
  final Widget child;
  final double maxHeight;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.surface,
      boxShadow: [
        BoxShadow(
          color: Color(0x140B2545),
          blurRadius: 24,
          offset: Offset(0, -4),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: maxHeight,
          minWidth: double.infinity,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: child,
        ),
      ),
    ),
  );
}

/// Andamio neutro para estímulos: fondo blanco, sin decoración ni animación.
/// [body] recibe todo el espacio libre y no hace scroll.
class TestScaffold extends StatelessWidget {
  const TestScaffold({
    super.key,
    required this.body,
    this.footer,
    this.header,
    this.onExit,
  });
  final Widget body;
  final Widget? footer;
  final Widget? header;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) => _ExitScope(
    onExit: onExit,
    child: Scaffold(
      backgroundColor: AppColors.testWhite,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              if (header != null || onExit != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.25),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            child: header ?? const SizedBox.shrink(),
                          ),
                        ),
                        if (onExit != null)
                          _ExitButton(onExit!, color: AppColors.testInk)
                        else
                          const SizedBox(width: 8),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: ClipRect(
                  child: SizedBox(width: double.infinity, child: body),
                ),
              ),
              if (footer != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: footer!,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Pantalla de instrucciones ilustrada.
class InstructionView extends StatelessWidget {
  const InstructionView({
    super.key,
    required this.title,
    required this.step,
    required this.illustration,
    required this.points,
    required this.primaryLabel,
    required this.onPrimary,
    this.onExit,
    this.notice,
    this.noticeKind = StatusKind.info,
    this.badge,
    this.primaryIcon,
    this.example,
    this.exampleTitle = 'Ejemplo',
  });
  final String title;
  final FlowStep step;
  final Widget illustration;
  final List<String> points;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onExit;
  final String? notice;
  final StatusKind noticeKind;

  /// Contenido entre la ilustración y los puntos, por ejemplo un EyeBadge.
  final Widget? badge;
  final IconData? primaryIcon;

  /// Ejemplo resuelto que se muestra tras los pasos.
  final Widget? example;
  final String exampleTitle;

  @override
  Widget build(BuildContext context) => FlowScaffold(
    title: title,
    step: step,
    onExit: onExit,
    footer: PrimaryButton(
      label: primaryLabel,
      onPressed: onPrimary,
      icon: primaryIcon,
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        illustration,
        if (badge != null) ...[const SizedBox(height: AppSpacing.md), badge!],
        const SizedBox(height: AppSpacing.lg),
        for (final (i, point) in points.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.tealSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      textScaler: TextScaler.noScaling,
                      style: AppText.label.copyWith(color: AppColors.teal),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(point, style: AppText.body),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (example != null) ...[
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(exampleTitle, style: AppText.heading),
                ),
                const SizedBox(height: AppSpacing.sm),
                example!,
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (notice != null) ...[
          const SizedBox(height: AppSpacing.xs),
          NoticeBanner(message: notice!, kind: noticeKind),
        ],
      ],
    ),
  );
}

/// Pregunta grande y fija en la cabecera de una prueba, con una línea de
/// contexto debajo (ojo, número de estímulo).
class TestPrompt extends StatelessWidget {
  const TestPrompt({super.key, required this.question, this.detail});
  final String question;
  final String? detail;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          question,
          style: const TextStyle(
            fontSize: 22,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: AppColors.testInk,
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 2),
          Text(
            detail!,
            style: const TextStyle(
              fontSize: 16,
              height: 1.25,
              color: AppColors.testInk,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Respuesta a una práctica: dice si acertó y cuál era la respuesta. Solo se
/// usa en prácticas, nunca en estímulos que puntúan.
class PracticeFeedback extends StatelessWidget {
  const PracticeFeedback({
    super.key,
    required this.step,
    required this.correct,
    required this.message,
    required this.onContinue,
    required this.continueLabel,
    this.onExit,
    this.visual,
    this.nextInfo,
  });
  final FlowStep step;
  final bool correct;
  final String message;
  final VoidCallback onContinue;
  final String continueLabel;
  final VoidCallback? onExit;

  /// Imagen de la respuesta correcta (por ejemplo, el anillo y su flecha).
  final Widget? visual;

  /// Qué viene después (por ejemplo, que la prueba real ya no corrige).
  final String? nextInfo;

  @override
  Widget build(BuildContext context) {
    final kind = correct ? StatusKind.ok : StatusKind.info;
    return FlowScaffold(
      title: correct ? '¡Muy bien!' : 'Fíjate en esto',
      step: step,
      onExit: onExit,
      footer: PrimaryButton(
        label: continueLabel,
        icon: Icons.arrow_forward_rounded,
        onPressed: onContinue,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoticeBanner(
            kind: kind,
            icon: correct
                ? Icons.check_circle_rounded
                : Icons.lightbulb_rounded,
            message: message,
          ),
          if (visual != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Center(child: visual),
          ],
          if (nextInfo != null) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(nextInfo!, style: AppText.body),
          ],
        ],
      ),
    );
  }
}

/// Devuelve true solo si el estudiante confirma que quiere salir.
Future<bool> showExitDialog(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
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
                child: const Text(
                  '¿Salir de la evaluación?',
                  style: AppText.title,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Perderás lo que has respondido hasta ahora y tendrás que '
                'empezar de nuevo.',
                style: AppText.bodyMuted,
              ),
              const SizedBox(height: AppSpacing.lg),
              PrimaryButton(
                label: 'Seguir evaluando',
                onPressed: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(height: AppSpacing.sm),
              SecondaryButton(
                label: 'Salir',
                icon: Icons.logout_rounded,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    ) ??
    false;
