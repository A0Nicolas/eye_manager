/// Análisis del posible tipo y grado de dificultad con los colores a partir
/// de las respuestas crudas de las láminas (fase 3). Dart puro.
///
/// Base: escalera de saturación por eje del HRR 4.ª ed. (Bailey, Neitz, Tait
/// y Neitz 2004, Vis Neurosci 21:431; Cole, Lian y Lakkis 2006, Clin Exp
/// Optom 89:73) y discordancias protán/deután como en Ishihara 22–25
/// (Kanehara; Birch 1997). Los cortes numéricos son regla propia del
/// prototipo, sin validar: hay que calibrarlos con los datos del piloto.
///
/// Es un cribado: se informa «patrón compatible con…», nunca un diagnóstico.
library;

import 'dart:math' as math;

import '../../../core/models.dart';

enum ColorProfileType { none, protan, deutan, redGreenUntyped, tritan, mixed }

enum ColorConfidence { high, moderate, low }

/// Un nivel de la escalera de un eje.
class AxisStep {
  const AxisStep({
    required this.level,
    required this.deltaUv,
    required this.seen,
  });

  /// 1 (más tenue) a 5 (rojo-verde) o 4 (tritán).
  final int level;

  /// Saturación real del nivel, en Δu′v′.
  final double deltaUv;

  /// Un elemento por figura de ese eje en ese nivel: ¿la vio?
  final List<bool> seen;

  int get misses => seen.where((s) => !s).length;
}

/// Reglas del análisis. Cada corte cita su fuente o es regla propia.
abstract final class ColorProfileRules {
  /// Déficit rojo-verde si el índice de error protán o deután llega a 20
  /// (regla propia del prototipo).
  static const deficitIndex = 20;

  /// …o con 2 errores o más desde L2. Adaptado del corte de 2 errores de
  /// las láminas de cribado del HRR (Cole et al. 2006, según su resumen);
  /// aplicarlo a esta escalera propia desde L2 es regla propia del prototipo.
  /// L1 queda fuera por ser el nivel más cercano al umbral normal.
  static const deficitErrors = 2;
  static const deficitFromLevel = 2;

  /// Umbral por eje: el nivel más saturado fallado, siempre que el eje tenga
  /// 2 errores o más (adaptado del corte de 2 errores del HRR, Bailey et al.
  /// 2004; regla propia del prototipo).
  static const thresholdErrors = 2;

  /// Tipo por discordancias (principio de Ishihara 22–25 y del HRR): n_PD −
  /// n_DP ≥ 2 y n_PD ≥ 3·máx(n_DP, 1). Regla propia del prototipo.
  static const typeMargin = 2;
  static const typeRatio = 3;

  /// Confianza alta: además, IEE del eje ≥ 15 puntos sobre el otro y
  /// umbrales separados 2 niveles o más. Regla propia.
  static const typeIndexGap = 15;
  static const typeThresholdGap = 2;

  /// Tritán: IEE_T ≥ 25 con IEE protán y deután < 15 (regla propia; los
  /// deutanes fallan láminas tritán en el HRR, así que se exige RG limpio).
  static const tritanIndex = 25;
  static const tritanMaxRedGreenIndex = 15;

  /// Confianza alta en tritán con IEE_T ≥ 50 (regla propia).
  static const tritanHighIndex = 50;

  /// Grado, adaptado de la estructura 5/3/2 del HRR (Bailey et al. 2004):
  /// moderado con algún error en L3 (T2–T3) y fuerte en L4–L5 (T4). Basta
  /// un error, como en el HRR. El HRR no tiene grado leve tritán: el «leve»
  /// tritán (solo T1) es regla propia del prototipo.
  static const moderateLevel = 3;
  static const strongLevel = 4;
  static const tritanModerateLevel = 2;
  static const tritanStrongLevel = 4;

  /// Validez (regla propia): 2 o más inconsistencias (fallar un nivel
  /// acertando los dos inferiores) o 2 o más toques en cuadrantes vacíos
  /// restan validez; un control fallado o una respuesta en lámina en blanco
  /// también (como la lámina vacía del HRR).
  static const maxInconsistencies = 1;
  static const maxFalseTaps = 1;

  /// Cribado con números en desacuerdo con una escalera normal: 2 errores o
  /// más (≤ 3 de 5) o alguna lectura alternativa (firma rojo-verde de las
  /// láminas de transformación de Ishihara). Regla propia.
  static const screeningMaxErrors = 1;
  static const maxAlternativeReads = 0;
}

class ColorProfile {
  const ColorProfile({
    required this.type,
    required this.grade,
    required this.confidence,
    required this.errorIndex,
    required this.thresholdLevel,
    required this.ladder,
    required this.protanOnlyMisses,
    required this.deutanOnlyMisses,
    required this.screeningCorrect,
    required this.screeningTotal,
    required this.alternativeReads,
    required this.blankResponses,
    required this.controlMisses,
    required this.inconsistencies,
    required this.falseTaps,
    required this.reliable,
    required this.outcome,
    required this.reasons,
  });

  final ColorProfileType type;

  /// null si no hay dificultad.
  final ColorSeverity? grade;
  final ColorConfidence confidence;

  /// Índice de error por eje (IEE, 0..100) para protán, deután y tritán.
  final Map<PlateAxis, int> errorIndex;

  /// Nivel más saturado fallado (null = ninguno o menos de 2 errores).
  final Map<PlateAxis, int?> thresholdLevel;

  /// Escalera de cada eje, de L1 a L5 (T1 a T4), para dibujarla con ✓/✗.
  final Map<PlateAxis, List<AxisStep>> ladder;

  /// n_PD: láminas rojo-verde donde falló la figura protán y vio la deután.
  final int protanOnlyMisses;

  /// n_DP: el caso inverso.
  final int deutanOnlyMisses;

  final int screeningCorrect;
  final int screeningTotal;

  /// Lecturas del número alternativo en las láminas de transformación.
  final int alternativeReads;

  /// Láminas en blanco en las que tocó algún cuadrante.
  final int blankResponses;

  /// Figuras de control acromáticas no vistas.
  final int controlMisses;
  final int inconsistencies;

  /// Toques en cuadrantes vacíos de láminas con figuras.
  final int falseTaps;
  final bool reliable;
  final ColorOutcome outcome;

  /// Frases cortas que explican el resultado (para el PDF).
  final List<String> reasons;
}

const _colorAxes = [PlateAxis.protan, PlateAxis.deutan, PlateAxis.tritan];

/// Perfil de una sesión; null en sesiones antiguas sin [ColorResult.records].
ColorProfile? colorProfileOf(ColorResult r) =>
    r.records.isEmpty ? null : profileOfRecords(r.records);

/// Perfil a partir de las respuestas crudas.
ColorProfile profileOfRecords(List<PlateRecord> records) {
  // --- Escalera por eje ---------------------------------------------------
  final steps = {for (final a in _colorAxes) a: <int, (double, List<bool>)>{}};
  var nPD = 0, nDP = 0, controlMisses = 0, falseTaps = 0, blank = 0;
  for (final r in records) {
    switch (r.kind) {
      case PlateRecordKind.blank:
        if (!r.timedOut && r.tapped.isNotEmpty) blank++;
      case PlateRecordKind.redGreenLadder || PlateRecordKind.tritanLadder:
        final occupied = {for (final f in r.figures) f.quadrant};
        if (!r.timedOut) {
          falseTaps += r.tapped.difference(occupied).length;
        }
        bool? protanSeen, deutanSeen;
        for (final f in r.figures) {
          final seen = r.saw(f);
          if (f.axis == PlateAxis.achromatic) {
            if (!seen) controlMisses++;
            continue;
          }
          if (f.axis == PlateAxis.protan) protanSeen = seen;
          if (f.axis == PlateAxis.deutan) deutanSeen = seen;
          final level = r.level ?? 1;
          final step = steps[f.axis]!.putIfAbsent(
            level,
            () => (r.deltaUv, <bool>[]),
          );
          step.$2.add(seen);
        }
        if (protanSeen == false && deutanSeen == true) nPD++;
        if (protanSeen == true && deutanSeen == false) nDP++;
      case PlateRecordKind.vanishing || PlateRecordKind.transformation:
        break;
    }
  }
  final ladder = {
    for (final a in _colorAxes)
      a: [
        for (final level in steps[a]!.keys.toList()..sort())
          AxisStep(
            level: level,
            deltaUv: steps[a]![level]!.$1,
            seen: List.unmodifiable(steps[a]![level]!.$2),
          ),
      ],
  };

  // --- Índices, umbrales y errores ---------------------------------------
  int index(PlateAxis a) {
    var errors = 0, items = 0;
    for (final s in ladder[a]!) {
      errors += s.level * s.misses;
      items += s.level * s.seen.length;
    }
    return items == 0 ? 0 : (100 * errors / items).round();
  }

  int misses(PlateAxis a, [int fromLevel = 1]) => ladder[a]!
      .where((s) => s.level >= fromLevel)
      .fold(0, (n, s) => n + s.misses);

  int? maxMissLevel(PlateAxis a) => ladder[a]!
      .where((s) => s.misses > 0)
      .map((s) => s.level)
      .fold<int?>(null, (m, l) => m == null ? l : math.max(m, l));

  final iee = {for (final a in _colorAxes) a: index(a)};
  final threshold = {
    for (final a in _colorAxes)
      a: misses(a) >= ColorProfileRules.thresholdErrors
          ? maxMissLevel(a)
          : null,
  };

  // --- Validez -------------------------------------------------------------
  var inconsistencies = 0;
  for (final a in _colorAxes) {
    final byLevel = {for (final s in ladder[a]!) s.level: s};
    bool passed(int l) => byLevel[l] != null && byLevel[l]!.misses == 0;
    for (final s in ladder[a]!) {
      if (s.misses > 0 && passed(s.level - 1) && passed(s.level - 2)) {
        inconsistencies++;
      }
    }
  }
  final reliable =
      controlMisses == 0 &&
      blank == 0 &&
      inconsistencies <= ColorProfileRules.maxInconsistencies &&
      falseTaps <= ColorProfileRules.maxFalseTaps;

  // --- Cribado con números -------------------------------------------------
  var screeningCorrect = 0, screeningTotal = 0, alternative = 0;
  for (final r in records) {
    if (r.kind != PlateRecordKind.vanishing &&
        r.kind != PlateRecordKind.transformation) {
      continue;
    }
    screeningTotal++;
    if (r.timedOut) continue;
    if (r.response == r.number) screeningCorrect++;
    if (r.kind == PlateRecordKind.transformation &&
        r.altNumber != null &&
        r.response == r.altNumber) {
      alternative++;
    }
  }

  // --- Tipo ------------------------------------------------------------------
  final ieeP = iee[PlateAxis.protan]!, ieeD = iee[PlateAxis.deutan]!;
  final ieeT = iee[PlateAxis.tritan]!;
  final rgDeficit =
      ieeP >= ColorProfileRules.deficitIndex ||
      ieeD >= ColorProfileRules.deficitIndex ||
      misses(PlateAxis.protan, ColorProfileRules.deficitFromLevel) +
              misses(PlateAxis.deutan, ColorProfileRules.deficitFromLevel) >=
          ColorProfileRules.deficitErrors;
  final tritanSignal =
      ieeT >= ColorProfileRules.tritanIndex && controlMisses == 0;
  final tritanClean =
      ieeP < ColorProfileRules.tritanMaxRedGreenIndex &&
      ieeD < ColorProfileRules.tritanMaxRedGreenIndex;

  bool discordant(int a, int b) =>
      a - b >= ColorProfileRules.typeMargin &&
      a >= ColorProfileRules.typeRatio * math.max(b, 1);
  final protanVotes = discordant(nPD, nDP);
  final deutanVotes = discordant(nDP, nPD);

  final ColorProfileType type;
  if (rgDeficit && tritanSignal) {
    type = ColorProfileType.mixed;
  } else if (rgDeficit) {
    type = protanVotes
        ? ColorProfileType.protan
        : deutanVotes
        ? ColorProfileType.deutan
        : ColorProfileType.redGreenUntyped;
  } else if (tritanSignal) {
    // Con algo de ruido rojo-verde (sin llegar a déficit) también se
    // informa tritán, con confianza baja, y se deriva: es preferible revisar
    // a pedir solo repetir (regla propia del prototipo).
    type = ColorProfileType.tritan;
  } else {
    type = ColorProfileType.none;
  }

  // --- Grado ------------------------------------------------------------------
  ColorSeverity redGreenGrade(int? level) => level == null
      ? ColorSeverity.mild
      : level >= ColorProfileRules.strongLevel
      ? ColorSeverity.strong
      : level >= ColorProfileRules.moderateLevel
      ? ColorSeverity.moderate
      : ColorSeverity.mild;
  int? maxOf(int? a, int? b) =>
      a == null ? b : (b == null ? a : math.max(a, b));
  final grade = switch (type) {
    ColorProfileType.none => null,
    ColorProfileType.protan => redGreenGrade(maxMissLevel(PlateAxis.protan)),
    ColorProfileType.deutan => redGreenGrade(maxMissLevel(PlateAxis.deutan)),
    ColorProfileType.redGreenUntyped || ColorProfileType.mixed => redGreenGrade(
      maxOf(maxMissLevel(PlateAxis.protan), maxMissLevel(PlateAxis.deutan)),
    ),
    ColorProfileType.tritan => switch (maxMissLevel(PlateAxis.tritan) ?? 1) {
      >= ColorProfileRules.tritanStrongLevel => ColorSeverity.strong,
      >= ColorProfileRules.tritanModerateLevel => ColorSeverity.moderate,
      _ => ColorSeverity.mild,
    },
  };

  // --- Confianza -----------------------------------------------------------
  final thrP = threshold[PlateAxis.protan] ?? 0;
  final thrD = threshold[PlateAxis.deutan] ?? 0;
  bool strongType(int iee1, int iee2, int thr1, int thr2) =>
      iee1 - iee2 >= ColorProfileRules.typeIndexGap &&
      thr1 - thr2 >= ColorProfileRules.typeThresholdGap;
  final ColorConfidence confidence;
  if (!reliable) {
    confidence = ColorConfidence.low;
  } else {
    confidence = switch (type) {
      ColorProfileType.none => ColorConfidence.high,
      ColorProfileType.protan =>
        strongType(ieeP, ieeD, thrP, thrD)
            ? ColorConfidence.high
            : ColorConfidence.moderate,
      ColorProfileType.deutan =>
        strongType(ieeD, ieeP, thrD, thrP)
            ? ColorConfidence.high
            : ColorConfidence.moderate,
      ColorProfileType.tritan =>
        !tritanClean
            ? ColorConfidence.low
            : ieeT >= ColorProfileRules.tritanHighIndex
            ? ColorConfidence.high
            : ColorConfidence.moderate,
      ColorProfileType.redGreenUntyped ||
      ColorProfileType.mixed => ColorConfidence.low,
    };
  }

  // --- Resultado -------------------------------------------------------------
  final screeningDisagrees =
      screeningTotal - screeningCorrect >
          ColorProfileRules.screeningMaxErrors ||
      alternative > ColorProfileRules.maxAlternativeReads;
  final ColorOutcome outcome;
  if (!reliable) {
    outcome = ColorOutcome.repeat;
  } else if (rgDeficit) {
    outcome = ColorOutcome.redGreenSuspect;
  } else if (type == ColorProfileType.tritan) {
    outcome = ColorOutcome.tritanSuspect;
  } else if (screeningDisagrees) {
    // Cribado alterado con escalera normal.
    outcome = ColorOutcome.repeat;
  } else {
    outcome = ColorOutcome.normal;
  }

  // --- Motivos --------------------------------------------------------------
  String level(PlateAxis a, int? l) =>
      l == null ? 'sin umbral' : '${a == PlateAxis.tritan ? 'T' : 'L'}$l';
  int items(PlateAxis a) => ladder[a]!.fold(0, (n, s) => n + s.seen.length);
  final reasons = <String>[
    'Índice de error (0 a 100): protán $ieeP, deután $ieeD, tritán $ieeT.',
    'Figuras no vistas: protán ${misses(PlateAxis.protan)} de '
        '${items(PlateAxis.protan)}, deután ${misses(PlateAxis.deutan)} de '
        '${items(PlateAxis.deutan)}, tritán ${misses(PlateAxis.tritan)} de '
        '${items(PlateAxis.tritan)}.',
    'Umbral: protán ${level(PlateAxis.protan, threshold[PlateAxis.protan])}, '
        'deután ${level(PlateAxis.deutan, threshold[PlateAxis.deutan])}, '
        'tritán ${level(PlateAxis.tritan, threshold[PlateAxis.tritan])}.',
    'En $nPD láminas no viste la figura protán pero sí la deután, y en '
        '$nDP al revés.',
    'Cribado con números: $screeningCorrect de $screeningTotal'
        '${alternative > 0 ? ', con $alternative '
                  '${alternative == 1 ? 'lectura alternativa' : 'lecturas alternativas'} '
                  '(típicas de la dificultad rojo-verde)' : ''}.',
    if (type == ColorProfileType.protan || type == ColorProfileType.deutan)
      confidence == ColorConfidence.high
          ? 'El tipo se apoya en las discordancias, en el índice y en '
                'umbrales separados 2 niveles o más.'
          : 'El tipo se apoya solo en las discordancias entre figuras.',
    if (type == ColorProfileType.redGreenUntyped)
      'Fallos parecidos en las figuras protán y deután: no se puede '
          'precisar el tipo.',
    if (type == ColorProfileType.mixed)
      'Fallos rojo-verde y tritán a la vez: en las láminas tipo HRR, las '
          'dificultades rojo-verde también fallan figuras tritán.',
    if (type == ColorProfileType.tritan)
      'La dificultad tritán congénita es muy poco frecuente: revisa que no '
          'haya filtros de pantalla activos.',
    if (blank > 0)
      'Tocaste algún cuadrante en $blank '
          '${blank == 1 ? 'lámina sin figuras' : 'láminas sin figuras'}.',
    if (controlMisses > 0)
      'No viste $controlMisses '
          '${controlMisses == 1 ? 'figura de control' : 'figuras de control'}, '
          'que se ven con cualquier visión del color.',
    if (inconsistencies > ColorProfileRules.maxInconsistencies)
      'La escalera fue inconsistente $inconsistencies veces: fallaste un '
          'nivel acertando los dos más tenues.',
    if (falseTaps > ColorProfileRules.maxFalseTaps)
      'Tocaste $falseTaps cuadrantes sin figura.',
    if (type == ColorProfileType.tritan && !tritanClean)
      'Hay también algunos fallos rojo-verde (sin llegar al corte): el tipo '
          'tritán es poco seguro, pero conviene revisarlo.',
    if (reliable && type == ColorProfileType.none && screeningDisagrees)
      'El cribado con números y la escalera no coinciden: conviene repetir.',
  ];

  return ColorProfile(
    type: type,
    grade: grade,
    confidence: confidence,
    errorIndex: Map.unmodifiable(iee),
    thresholdLevel: Map.unmodifiable(threshold),
    ladder: Map.unmodifiable(ladder),
    protanOnlyMisses: nPD,
    deutanOnlyMisses: nDP,
    screeningCorrect: screeningCorrect,
    screeningTotal: screeningTotal,
    alternativeReads: alternative,
    blankResponses: blank,
    controlMisses: controlMisses,
    inconsistencies: inconsistencies,
    falseTaps: falseTaps,
    reliable: reliable,
    outcome: outcome,
    reasons: List.unmodifiable(reasons),
  );
}

String gradeLabel(ColorSeverity g) => switch (g) {
  ColorSeverity.mild => 'leve',
  ColorSeverity.moderate => 'moderado',
  ColorSeverity.strong => 'fuerte',
};

String confidenceLabel(ColorConfidence c) => switch (c) {
  ColorConfidence.high => 'alta',
  ColorConfidence.moderate => 'moderada',
  ColorConfidence.low => 'baja',
};

/// Frase para el estudiante: tipo, grado y confianza, y qué significa.
String colorProfileSummary(ColorProfile p) {
  final detail = p.grade == null
      ? ''
      : ', grado ${gradeLabel(p.grade!)}, confianza '
            '${confidenceLabel(p.confidence)}';
  final main = switch (p.type) {
    ColorProfileType.none =>
      'Sin señales de dificultad con los colores en estas láminas.',
    ColorProfileType.protan =>
      'Patrón compatible con dificultad de tipo protán (rojo)$detail: los '
          'rojos pueden verse más oscuros y confundirse con verdes.',
    ColorProfileType.deutan =>
      'Patrón compatible con dificultad de tipo deután (verde)$detail: los '
          'verdes y los rojos pueden confundirse.',
    ColorProfileType.redGreenUntyped =>
      'Patrón compatible con dificultad rojo-verde, sin tipo definido'
          '$detail: los rojos y los verdes pueden confundirse.',
    ColorProfileType.tritan =>
      'Patrón compatible con dificultad de tipo tritán (azul-amarillo)'
          '$detail: los azules pueden confundirse con verdes y los amarillos '
          'con grises.',
    ColorProfileType.mixed =>
      'Patrón mixto, rojo-verde y azul-amarillo$detail: varios colores '
          'pueden confundirse.',
  };
  // Sin respuestas confiables no se da tipo ni grado como conclusión.
  if (!p.reliable) {
    return 'Hubo respuestas poco confiables: conviene repetir la prueba de '
        'color antes de sacar conclusiones.';
  }
  return main;
}
