import 'dart:convert';
import 'dart:io';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/questionnaire/domain/cvsq.dart';
import 'package:eye_manager/features/history/data/report_pdf.dart';
import 'package:eye_manager/features/history/data/session_codec.dart';
import 'package:eye_manager/features/history/data/session_csv.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/interpretation/domain/interpretation.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../interpretation/session_fixture.dart';

SessionResult full() => session(
  symptoms: 3,
  centi: 30,
  dial: 2,
  duo: DuochromeAnswer.red,
  correct: 12,
  type: ColorType.deutan,
  faceLost: true,
  pauses: 2,
  timeouts: 4,
);

void expectSame(SessionResult a, SessionResult b) =>
    expect(jsonEncode(sessionToJson(a)), jsonEncode(sessionToJson(b)));

void main() {
  group('codec', () {
    test('ida y vuelta conserva todo', () {
      final s = full();
      final back = sessionFromJson(
        (jsonDecode(jsonEncode(sessionToJson(s))) as Map)
            .cast<String, Object?>(),
      );
      expectSame(back, s);
      expect(back.acuity[Eye.right]!.logMarCenti, 30);
      expect(back.acuity[Eye.right]!.faceLost, isTrue);
      expect(back.refraction[Eye.right]!.duochrome, DuochromeAnswer.red);
      expect(back.color!.type, ColorType.deutan);
      expect(back.color!.timeouts, 4);
      expect(back.calibration!.lux, 300);
      expect(back.date, s.date);
    });

    test('sesión vacía y agudeza peor que 1,0', () {
      final empty = SessionResult(code: 'X', date: DateTime(2026));
      expectSame(sessionFromJson(sessionToJson(empty)), empty);
      final worst = session(centi: null);
      expect(
        sessionFromJson(sessionToJson(worst)).acuity[Eye.right]!.logMarCenti,
        isNull,
      );
    });

    test('v3: ensayos, intervalo y etapas obligatorias', () {
      final s = SessionResult(
        code: 'EM-2',
        date: DateTime(2026, 12, 3),
        requiredStages: {SessionStage.acuity},
      );
      s.acuity[Eye.left] = const AcuityResult(
        eye: Eye.left,
        logMarCenti: 32,
        ciLowCenti: 24,
        ciHighCenti: 40,
        catchFailed: 1,
        screenLimited: true,
        durationMs: 70500,
        trials: [
          Trial(
            level: 40,
            stimulus: 'upRight',
            response: null,
            correct: false,
            rtMs: 1200,
            choices: 8,
            control: true,
            afterPause: true,
          ),
          Trial(
            level: 100,
            stimulus: 'up',
            response: 'up',
            correct: true,
            rtMs: 640,
            practice: true,
          ),
        ],
      );
      final json = sessionToJson(s);
      expect(json['v'], sessionSchemaVersion);
      final back = sessionFromJson(
        (jsonDecode(jsonEncode(json)) as Map).cast<String, Object?>(),
      );
      expectSame(back, s);
      final a = back.acuity[Eye.left]!;
      expect((a.logMarCenti, a.ciLowCenti, a.ciHighCenti), (32, 24, 40));
      expect(a.trials.first.response, isNull);
      expect(a.trials.first.control, isTrue);
      expect(a.trials.last.practice, isTrue);
      expect(back.requiredStages, {SessionStage.acuity});
    });

    test('una versión futura no se lee a medias', () {
      expect(
        () => sessionFromJson({
          'v': sessionSchemaVersion + 1,
          'code': 'X',
          'date': '2026-12-01',
        }),
        throwsFormatException,
      );
    });
  });

  group('migración v1', () {
    // Tal como lo escribía el codec v1 del parche de fase 1.
    const v1Json =
        '{"v":1,"code":"EM-V1","date":"2026-12-02T10:00:00.000",'
        '"calibration":{"distanceCm":40.2,"lux":300.0,"brightness":1.0,'
        '"demo":false},'
        '"acuity":{"right":{"logMarTenths":3,"faceLost":true,'
        '"distancePauses":2},'
        '"left":{"logMarTenths":null,"faceLost":false,"distancePauses":0}},'
        '"refraction":{"right":{"dialClockHour":2,"duochrome":"red"},'
        '"left":{"dialClockHour":null,"duochrome":"equal"}},'
        '"color":{"correct":18,"total":21,"timeouts":1,"type":null}}';

    void expectV1(SessionResult s) {
      expect(s.code, 'EM-V1');
      final r = s.acuity[Eye.right]!, l = s.acuity[Eye.left]!;
      // Décimas × 10; null (peor que 1,0) se conserva.
      expect(r.logMarCenti, 30);
      expect(l.logMarCenti, isNull);
      expect(l.worstCaseCenti, 110);
      expect(r.ciLowCenti, isNull);
      expect(r.trials, isEmpty);
      expect(r.faceLost, isTrue);
      expect(r.distancePauses, 2);
      expect(s.requiredStages, v1RequiredStages);
      expect(s.valid, isTrue);
      final i = interpret(s);
      expect(i.eyes[Eye.right]!.acuity, AcuityStatus.borderline);
      expect(i.eyes[Eye.left]!.acuity, AcuityStatus.reduced);
      expect(i.recommendation, Recommendation.refer);
      final row = Map.fromIterables(csvHeader, sessionRow(s));
      expect(row['od_logmar'], '0.30');
      expect(row['oi_logmar'], '1.10');
      // Una sola respuesta de dial y duocromática: se conserva, sin señal.
      final rr = s.refraction[Eye.right]!, rl = s.refraction[Eye.left]!;
      expect(rr.dialMeridians, [30]);
      expect(rr.duochromeAnswers, [DuochromeAnswer.red]);
      expect((rr.axisDeg, rr.duochrome), (null, null));
      expect(rl.dialMeridians, [null]);
      expect(rl.duochromeAnswers, [DuochromeAnswer.equal]);
      expect(i.eyes[Eye.right]!.signs, isEmpty);
      expect(row['od_dial_eje'], '');
      expect(row['od_dial_consistencia'], '1');
    }

    test('cuestionario: ida y vuelta y puntaje recalculado', () {
      final s = full()
        ..questionnaire = questionnaireResult(
          ageRange: AgeRange.from25to39,
          wearsCorrection: false,
          correctionOn: null,
          answers: [
            for (var i = 0; i < 16; i++)
              switch (i % 3) {
                0 => (frequency: CvsqFrequency.never, intensity: null),
                1 => (
                  frequency: CvsqFrequency.occasionally,
                  intensity: CvsqIntensity.intense,
                ),
                _ => (
                  frequency: CvsqFrequency.often,
                  intensity: CvsqIntensity.intense,
                ),
              },
          ],
        );
      final json = jsonDecode(jsonEncode(sessionToJson(s))) as Map;
      // Solo respuestas crudas: el puntaje se recalcula.
      expect((json['questionnaire'] as Map).containsKey('score'), isFalse);
      final back = sessionFromJson(json.cast<String, Object?>());
      expectSame(back, s);
      final q = back.questionnaire!;
      // 5 ítems × 1 + 5 ítems × 2 = 15.
      expect(q.score, 15);
      expect(q.positive, isTrue);
      expect(q.ageRange, AgeRange.from25to39);
      expect(q.correctionOn, isNull);
      expect(q.answers[1].intensity, CvsqIntensity.intense);
    });

    test('v3 sin cuestionario sigue completa con sus etapas', () {
      final s = sessionFromJson({
        'v': 3,
        'code': 'EM-V3',
        'date': '2026-12-04T10:00:00.000',
        'requiredStages': ['calibration', 'acuity', 'refraction', 'color'],
      });
      expect(s.questionnaire, isNull);
      expect(s.requiredStages, isNot(contains(SessionStage.questionnaire)));
      expect(s.has(SessionStage.questionnaire), isFalse);
      final row = Map.fromIterables(csvHeader, sessionRow(s));
      expect(row['cvsq_puntaje'], '');
      expect(row['edad_rango'], '');
    });

    test('refracción: campos opcionales del estímulo, misma versión', () {
      expect(sessionSchemaVersion, greaterThanOrEqualTo(5));
      final s = SessionResult(code: 'EM-R', date: DateTime(2026, 12, 7));
      s.refraction[Eye.left] = refractionResult(
        Eye.left,
        dialMeridians: const [90, 95, null],
        duochromeAnswers: const [DuochromeAnswer.equal],
        dialLineArcmin: 2.6,
        dialDiameterMm: 55.5,
      );
      final json = (jsonDecode(jsonEncode(sessionToJson(s))) as Map)
          .cast<String, Object?>();
      final r = sessionFromJson(json).refraction[Eye.left]!;
      expect(r.stimulusVersion, refractionStimulusVersion);
      expect(r.dialLineArcmin, 2.6);
      expect(r.dialDiameterMm, 55.5);
      expect(r.axisDeg, isNotNull);
      // Un registro v4 anterior, sin los campos nuevos, se sigue leyendo.
      final old = sessionFromJson({
        'v': 4,
        'code': 'EM-V4',
        'date': '2026-12-05T10:00:00.000',
        'requiredStages': ['calibration', 'acuity', 'refraction', 'color'],
        'refraction': {
          'right': {
            'dialMeridians': [null, null, null],
            'duochromeAnswers': ['red', 'red', 'red', 'green'],
          },
        },
      }).refraction[Eye.right]!;
      expect(old.stimulusVersion, 1);
      expect((old.dialLineArcmin, old.dialDiameterMm), (null, null));
      expect(old.duochrome, DuochromeAnswer.red);
      // Enteros en el JSON también se leen como double.
      final ints = sessionFromJson({
        ...json,
        'refraction': {
          'left': {
            'dialMeridians': [null],
            'duochromeAnswers': ['equal'],
            'stimulusVersion': 2,
            'dialLineArcmin': 3,
            'dialDiameterMm': 60,
          },
        },
      }).refraction[Eye.left]!;
      expect((ints.dialLineArcmin, ints.dialDiameterMm), (3.0, 60.0));
    });

    test('v2: refracción de una sola respuesta', () {
      final s = sessionFromJson({
        'v': 2,
        'code': 'EM-V2',
        'date': '2026-12-03T10:00:00.000',
        'requiredStages': ['calibration', 'acuity', 'refraction', 'color'],
        'refraction': {
          'right': {'dialClockHour': 6, 'duochrome': 'green'},
        },
      });
      final r = s.refraction[Eye.right]!;
      expect(r.dialMeridians, [90]);
      expect(r.duochromeAnswers, [DuochromeAnswer.green]);
      expect((r.axisDeg, r.duochrome), (null, null));
      expect(r.stimulusVersion, 1);
    });

    test('desde JSON', () {
      expectV1(
        sessionFromJson((jsonDecode(v1Json) as Map).cast<String, Object?>()),
      );
    });

    test('desde una base SQLite de la fase 1', () async {
      sqfliteFfiInit();
      final dir = await Directory.systemTemp.createTemp('eye_manager_v1');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'eye_manager.db');
      // Esquema y fila exactamente como los dejaba la fase 1.
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE sessions (
              code TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              valid INTEGER NOT NULL,
              recommendation TEXT NOT NULL,
              json TEXT NOT NULL
            )'''),
        ),
      );
      await old.insert('sessions', {
        'code': 'EM-V1',
        'date': '2026-12-02T10:00:00.000',
        'valid': 1,
        'recommendation': 'refer',
        'json': v1Json,
      });
      await old.close();

      final repo = SqliteSessionRepository(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(repo.close);
      final all = await repo.all();
      expect(all, hasLength(1));
      expectV1(all.single);

      // Al volver a guardarla se escribe en v2 y no cambia.
      await repo.save(all.single);
      final again = (await repo.all()).single;
      expectV1(again);
      expect(again.acuity[Eye.right]!.logMarCenti, 30);
    });
  });

  group('csv', () {
    test('encabezado y filas del mismo largo', () {
      final csv = sessionsToCsv([full(), session()]);
      expect(csv, startsWith('﻿codigo,fecha,'));
      final lines = csv.substring(1).trimRight().split('\r\n');
      expect(lines, hasLength(3));
      for (final l in lines) {
        expect(l.split(','), hasLength(csvHeader.length));
      }
    });

    test('valores de una sesión', () {
      final row = Map.fromIterables(csvHeader, sessionRow(full()));
      expect(row['codigo'], 'EM-1');
      expect(row['valida'], '1');
      expect(row['recomendacion'], 'derivar');
      expect(row['confiabilidad'], 'medium');
      expect(row['od_logmar'], '0.30');
      expect(row['od_estado'], 'borderline');
      expect(row['od_senales_orientativas'], 'duochromeRed|dialLine');
      // Dial en la hora 2 sin girar: meridiano 30°, 3 de 3; rojo 4 de 4.
      expect(row['od_dial_eje'], '30');
      expect(row['od_dial_consistencia'], '3');
      expect(row['od_duo'], 'red');
      expect(row['od_duo_consistencia'], '4');
      expect(row['oi_dial_eje'], '');
      expect(row['oi_dial_consistencia'], '3');
      expect(row['oi_duo'], '');
      expect(row['oi_duo_consistencia'], '4');
      expect(row['oi_logmar'], '0.00');
      expect(row['diferencia_interocular_logmar'], '0.30');
      expect(row['color_aciertos'], '12');
      expect(row['color_tipo'], 'deutan');
      expect(row['clinico_od_esfera'], '');
      expect(row['cvsq_puntaje'], '6');
      expect(row['cvsq_positivo'], '1');
      expect(row['edad_rango'], 'from18to24');
      expect(row['usa_lentes'], '1');
      expect(row['lentes_puestos'], '1');
    });

    test('peor que 1,0 se exporta como 1.10', () {
      final row = Map.fromIterables(
        csvHeader,
        sessionRow(session(centi: null)),
      );
      expect(row['od_logmar'], '1.10');
      expect(row['od_snellen'], 'peor que 20/200');
    });

    test('escapa comas y comillas', () {
      final s = SessionResult(code: 'A,"B"', date: DateTime(2026));
      expect(sessionsToCsv([s]), contains('"A,""B"""'));
    });
  });

  group('sqlite', () {
    late SqliteSessionRepository repo;
    setUp(() {
      sqfliteFfiInit();
      repo = SqliteSessionRepository(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
    });
    tearDown(() => repo.close());

    test('guarda, lista por fecha, reemplaza y borra', () async {
      final a = full();
      final b = SessionResult(code: 'EM-2', date: DateTime(2026, 12, 2));
      await repo.save(a);
      await repo.save(b);
      var all = await repo.all();
      expect(all.map((s) => s.code), ['EM-2', 'EM-1']);
      expectSame(all.last, a);

      a.color = const ColorResult(correct: 21);
      await repo.save(a);
      all = await repo.all();
      expect(all, hasLength(2));
      expect(all.last.color!.correct, 21);

      await repo.delete('EM-2');
      expect((await repo.all()).map((s) => s.code), ['EM-1']);
    });
  });

  group('pdf', () {
    for (final (name, s) in [
      ('completa', full()),
      ('vacía', SessionResult(code: 'X', date: DateTime(2026))),
      ('normal', session()),
    ]) {
      test('se genera: $name', () async {
        final bytes = await buildReportPdf(s);
        expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
        expect(bytes.length, greaterThan(1000));
      });
    }
  });
}
