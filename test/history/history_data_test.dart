import 'dart:convert';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/history/data/report_pdf.dart';
import 'package:eye_manager/features/history/data/session_codec.dart';
import 'package:eye_manager/features/history/data/session_csv.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../interpretation/session_fixture.dart';

SessionResult full() => session(
  tenths: 3,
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
      expect(back.acuity[Eye.right]!.logMarTenths, 3);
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
      final worst = session(tenths: null);
      expect(
        sessionFromJson(sessionToJson(worst)).acuity[Eye.right]!.logMarTenths,
        isNull,
      );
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
      expect(row['od_logmar'], '0.3');
      expect(row['od_estado'], 'borderline');
      expect(row['od_senales_orientativas'], 'duochromeRed|dialLine');
      expect(row['oi_logmar'], '0.0');
      expect(row['diferencia_interocular_logmar'], '0.3');
      expect(row['color_aciertos'], '12');
      expect(row['color_tipo'], 'deutan');
      expect(row['clinico_od_esfera'], '');
    });

    test('peor que 1,0 se exporta como 1.1', () {
      final row = Map.fromIterables(
        csvHeader,
        sessionRow(session(tenths: null)),
      );
      expect(row['od_logmar'], '1.1');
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
