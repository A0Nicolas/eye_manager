/// Cuerpo de `POST /sessions` (Dart puro).
///
/// Contrato: documentacion/api_contrato.md. El `payload` es el JSON de
/// session_codec más `questionnaire.score`, que la app calcula al enviar
/// para que el servidor llene `cvsq_score`.
library;

import '../../../core/models.dart';
import '../../history/data/session_codec.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../color_vision/domain/color_profile.dart';
import '../../questionnaire/domain/cvsq.dart';

Map<String, Object?> sessionUploadBody(SessionResult session) {
  final i = interpret(session);
  return {
    'code': session.code,
    'date': utcIso(session.date),
    'schema_version': sessionSchemaVersion,
    'valid': i.valid,
    'recommendation': i.recommendation.name,
    'payload': sessionUploadPayload(session),
  };
}

/// JSON de session_codec con el puntaje del CVS-Q y el perfil de color
/// añadidos.
Map<String, Object?> sessionUploadPayload(SessionResult session) {
  final payload = sessionToJson(session);
  final q = session.questionnaire;
  final encoded = payload['questionnaire'];
  if (q != null && encoded is Map) {
    payload['questionnaire'] = {
      ...encoded.cast<String, Object?>(),
      'score': _score(q),
    };
  }
  final color = payload['color'];
  final profile = session.color == null ? null : colorProfileOf(session.color!);
  if (profile != null && color is Map) {
    payload['color'] = {
      ...color.cast<String, Object?>(),
      'profile': colorProfileToJson(profile),
    };
  }
  return payload;
}

/// Resumen del perfil de color que el servidor guarda en columnas
/// (`color.profile` en documentacion/api_contrato.md).
Map<String, Object?> colorProfileToJson(ColorProfile p) => {
  'type': p.type.name,
  'grade': p.grade?.name,
  'confidence': p.confidence.name,
  'errorIndex': {
    for (final a in [PlateAxis.protan, PlateAxis.deutan, PlateAxis.tritan])
      a.name: p.errorIndex[a] ?? 0,
  },
  'reliable': p.reliable,
};

/// Se recalcula desde las respuestas, como al leer la sesión; si están
/// incompletas, queda el puntaje guardado.
int _score(QuestionnaireResult q) {
  try {
    return cvsqScore(q.answers);
  } on Error {
    return q.score;
  }
}

/// ISO 8601 en UTC sin milisegundos, como `2026-12-06T21:06:21Z`.
String utcIso(DateTime date) {
  final s = date.toUtc().toIso8601String();
  final dot = s.indexOf('.');
  return dot == -1 ? s : '${s.substring(0, dot)}Z';
}
