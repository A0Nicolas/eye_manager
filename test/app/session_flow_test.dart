import 'dart:async';
import 'dart:math';

import 'package:eye_manager/app/app.dart';
import 'package:eye_manager/app/session_flow.dart';
import 'package:eye_manager/core/device_service.dart';
import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/acuity/presentation/acuity_screen.dart';
import 'package:eye_manager/features/calibration/presentation/calibration_screen.dart';
import 'package:eye_manager/features/calibration/presentation/distance_check_view.dart';
import 'package:eye_manager/features/color_vision/presentation/color_test_screen.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:eye_manager/features/refraction/presentation/refraction_screen.dart';
import 'package:eye_manager/features/auth/domain/api_error.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/questionnaire/presentation/questionnaire_screen.dart';
import 'package:eye_manager/features/result/presentation/result_screen.dart';
import 'package:eye_manager/features/sync/data/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../interpretation/session_fixture.dart' show questionnaire;
import '../sync/sync_test.dart' show FakeUploader;

class FakeDevice extends DeviceService {
  FakeDevice({this.dpi = 260.11});
  final double dpi;
  double level = -1;
  bool awake = false;

  @override
  Future<ScreenMetrics> screenMetrics() async => ScreenMetrics(dpi, dpi);
  @override
  Future<FrontCameraOptics?> frontCameraOptics() async =>
      const FrontCameraOptics(2.76, 3.65);
  @override
  Future<void> setBrightness(double value) async => level = value;
  @override
  Future<double> brightness() async => level;
  @override
  Future<void> keepScreenOn(bool on) async => awake = on;
  @override
  Future<List<String>> displayFilters() async => const [];
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<double?> loadFocalRatio() async => null;
  @override
  Future<void> saveFocalRatio(double? ratio) async {}
  @override
  Stream<double> lux() => Stream.value(300);
}

class FakeMonitor extends DistanceMonitor {
  int stops = 0;
  bool disposed = false;

  DistanceStatus current = DistanceStatus.ok;
  @override
  DistanceStatus get status => current;
  @override
  double? get distanceCm => 40;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async => stops++;
  @override
  void dispose() {
    disposed = true;
    super.dispose();
  }
}

void main() {
  late FakeDevice device;
  late FakeMonitor monitor;

  setUp(() {
    device = FakeDevice();
    monitor = FakeMonitor();
  });

  Future<void> pumpFlow(
    WidgetTester tester, {
    SessionRepository? repository,
    String? userId,
    SyncService? sync,
  }) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 1.875;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SessionFlow(
                  device: device,
                  monitor: monitor,
                  repository: repository,
                  userId: userId,
                  sync: sync,
                ),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await settle(tester);
  }

  T screen<T extends Widget>(WidgetTester tester) =>
      tester.widget<T>(find.byType(T));

  /// Primero el cuestionario, sin cámara; luego la calibración.
  Future<void> answerQuestionnaire(WidgetTester tester) async {
    expect(find.byType(CalibrationScreen), findsNothing);
    screen<QuestionnaireScreen>(tester).onDone(questionnaire(often: 4));
    await settle(tester);
    expect(find.byType(CalibrationScreen), findsOneWidget);
  }

  Future<SessionResult> runTo(
    WidgetTester tester, {
    required CalibrationResult calibration,
  }) async {
    await answerQuestionnaire(tester);
    screen<CalibrationScreen>(tester).onDone(calibration);
    await settle(tester);
    // Un solo cambio de ojo: agudeza y refracción del derecho, luego del
    // izquierdo.
    for (final (eye, centi) in [(Eye.right, 0), (Eye.left, 50)]) {
      final a = screen<AcuityScreen>(tester);
      expect(a.eye, eye);
      expect(a.dpi, 260.11);
      expect(a.demo, calibration.demo);
      a.onDone(AcuityResult(eye: eye, logMarCenti: centi));
      await settle(tester);
      final r = screen<RefractionScreen>(tester);
      expect(r.eye, eye);
      expect(r.demo, calibration.demo);
      // La distancia sigue bien: no vuelve a pedir taparse el ojo.
      expect(r.checkFirst, isFalse);
      r.onDone(
        refractionResult(
          eye,
          dialMeridians: const [null, null, null],
          duochromeAnswers: List.filled(
            4,
            eye == Eye.left ? DuochromeAnswer.red : DuochromeAnswer.equal,
          ),
        ),
      );
      await settle(tester);
    }
    // Antes del color se vuelve a exigir distancia y luz.
    final check = screen<DistanceCheckView>(tester);
    expect(check.coverEye, isFalse);
    expect(check.demo, calibration.demo);
    expect(monitor.stops, 0);
    check.onReady();
    await settle(tester);
    expect(monitor.stops, 1);
    screen<ColorTestScreen>(tester).onDone(const ColorResult(correct: 20));
    await settle(tester);
    return screen<ResultScreen>(tester).session;
  }

  test('el código es anónimo, legible y varía', () {
    final r = Random(1);
    final codes = {for (var i = 0; i < 200; i++) newSessionCode(r)};
    expect(codes.length, 200);
    for (final c in codes) {
      expect(c, matches(RegExp(r'^EM-[A-HJ-NP-Z2-9]{6}$')));
    }
  });

  testWidgets('la app abre en el inicio', (tester) async {
    await tester.pumpWidget(
      EyeManagerApp(repository: MemorySessionRepository()),
    );
    expect(find.text('Comenzar evaluación'), findsOneWidget);
    expect(find.text('Historial'), findsOneWidget);
  });

  testWidgets('recorrido válido: cada resultado en su ojo', (tester) async {
    await pumpFlow(tester);
    final s = await runTo(
      tester,
      calibration: const CalibrationResult(
        distanceCm: 40,
        lux: 300,
        brightness: 1,
      ),
    );
    expect(s.valid, isTrue);
    expect(s.acuity[Eye.right]!.logMarCenti, 0);
    expect(s.acuity[Eye.left]!.logMarCenti, 50);
    expect(s.refraction[Eye.left]!.duochrome, DuochromeAnswer.red);
    expect(s.questionnaire!.score, 8);
    expect(s.questionnaire!.positive, isTrue);
    expect(find.text('Molestias frecuentes al usar pantallas'), findsOneWidget);
    expect(find.text('Resultado no válido'), findsNothing);
    expect(find.textContaining('Agudeza reducida'), findsWidgets);
    expect(find.textContaining('Sospecha de miopía'), findsNothing);
  });

  testWidgets('si la distancia no está bien, la refracción la comprueba', (
    tester,
  ) async {
    await pumpFlow(tester);
    await answerQuestionnaire(tester);
    screen<CalibrationScreen>(
      tester,
    ).onDone(const CalibrationResult(distanceCm: 40, lux: 300, brightness: 1));
    await settle(tester);
    monitor.current = DistanceStatus.tooFar;
    screen<AcuityScreen>(tester)
        .onDone(const AcuityResult(eye: Eye.right, logMarCenti: 0));
    await settle(tester);
    final r = screen<RefractionScreen>(tester);
    expect(r.eye, Eye.right);
    expect(r.checkFirst, isTrue);
    expect(find.byType(DistanceCheckView), findsOneWidget);
  });

  testWidgets('al llegar al resultado se guarda en el historial', (
    tester,
  ) async {
    final repo = MemorySessionRepository();
    await pumpFlow(tester, repository: repo);
    final s = await runTo(
      tester,
      calibration: const CalibrationResult(
        distanceCm: 40,
        lux: 300,
        brightness: 1,
      ),
    );
    final saved = await repo.all();
    expect(saved.single.code, s.code);
    await settle(tester);
    expect(find.textContaining('Guardado en el historial'), findsOneWidget);
  });

  for (final online in [true, false]) {
    testWidgets('con cuenta, tras guardar intenta enviar (red: $online)', (
      tester,
    ) async {
      final repo = MemorySessionRepository();
      final server = FakeUploader();
      if (!online) server.failWith = const ApiException(ApiErrorCode.network);
      final sync = SyncService(
        repository: repo,
        uploader: server,
        userId: () async => 'u1',
      );
      await pumpFlow(tester, repository: repo, userId: 'u1', sync: sync);
      final s = await runTo(
        tester,
        calibration: const CalibrationResult(
          distanceCm: 40,
          lux: 300,
          brightness: 1,
        ),
      );
      await settle(tester);
      final record = (await repo.records()).single;
      expect(record.session.code, s.code);
      expect(record.userId, 'u1');
      expect(server.calls, 1);
      expect(record.status, online ? SyncStatus.synced : SyncStatus.pending);
      if (online) expect(server.received.keys, {s.code});
      expect(find.textContaining('Guardado en el historial'), findsOneWidget);
    });
  }

  testWidgets('sin cuenta no se envía aunque haya servicio', (tester) async {
    final repo = MemorySessionRepository();
    final server = FakeUploader();
    final sync = SyncService(
      repository: repo,
      uploader: server,
      userId: () async => 'u1',
    );
    await pumpFlow(tester, repository: repo, sync: sync);
    await runTo(
      tester,
      calibration: const CalibrationResult(
        distanceCm: 40,
        lux: 300,
        brightness: 1,
      ),
    );
    await settle(tester);
    expect(server.calls, 0);
    expect((await repo.records()).single.status, SyncStatus.localOnly);
  });

  testWidgets('demo de extremo a extremo: no válido', (tester) async {
    await pumpFlow(tester);
    final s = await runTo(
      tester,
      calibration: const CalibrationResult(
        distanceCm: 40,
        lux: 300,
        brightness: 1,
        demo: true,
      ),
    );
    expect(s.complete, isTrue);
    expect(s.valid, isFalse);
    expect(find.textContaining('no válido'), findsWidgets);
    expect(find.textContaining('Sin hallazgos'), findsNothing);
  });

  testWidgets('Atrás pregunta; al salir libera cámara y pantalla', (
    tester,
  ) async {
    await pumpFlow(tester);
    expect(device.awake, isTrue);
    unawaited(tester.binding.handlePopRoute());
    await settle(tester);
    expect(find.byType(SessionFlow), findsOneWidget);
    expect(monitor.disposed, isFalse);
    final exit = find.textContaining('Salir');
    expect(exit, findsWidgets);
    await tester.tap(exit.last);
    await settle(tester);
    expect(find.byType(SessionFlow), findsNothing);
    expect(monitor.disposed, isTrue);
    expect(device.awake, isFalse);
    expect(device.level, -1);
  });

  testWidgets('sin dpi creíble no se puede evaluar', (tester) async {
    device = FakeDevice(dpi: 0);
    await pumpFlow(tester);
    expect(find.text('Volver al inicio'), findsOneWidget);
    expect(find.byType(CalibrationScreen), findsNothing);
  });
}

/// Sin pumpAndSettle: hay pantallas con animación permanente.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
