import 'dart:async';

import 'package:camera/camera.dart';
import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/features/calibration/data/camera_distance_monitor.dart';
import 'package:eye_manager/features/calibration/data/frame.dart';
import 'package:eye_manager/features/calibration/data/plugin_sources.dart';
import 'package:eye_manager/features/calibration/domain/distance_estimator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

const _front = CameraDescription(
  name: 'f',
  lensDirection: CameraLensDirection.front,
  sensorOrientation: 270,
);

class _Controller extends Fake implements CameraController {
  Completer<void>? initGate;
  Completer<void>? streamGate;
  Completer<void>? disposeGate;
  Object? initError;
  bool streaming = false;
  int disposed = 0, stopped = 0;

  @override
  CameraValue get value =>
      const CameraValue.uninitialized(_front)
          .copyWith(isInitialized: true, isStreamingImages: streaming);

  @override
  Future<void> initialize() async {
    await initGate?.future;
    if (initError != null) throw initError!;
  }

  @override
  Future<void> startImageStream(onLatestImageAvailable onAvailable) async {
    await streamGate?.future;
    streaming = true;
  }

  @override
  Future<void> stopImageStream() async {
    stopped++;
    streaming = false;
  }

  /// Como el plugin: espera a que termine initialize.
  @override
  Future<void> dispose() async {
    await initGate?.future;
    await disposeGate?.future;
    disposed++;
  }

  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

class _NoDetector implements EyeDetector {
  @override
  Future<FaceSample?> detect(CameraFrame frame) async => null;
  @override
  Future<void> close() async {}
}

void main() {
  PluginFrameSource source(_Controller c) => PluginFrameSource(
    listCameras: () async => [_front],
    newController: (_) => c,
  );

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// Guarda el desenlace de abrir sin bloquear la prueba.
  List<Object?> open(PluginFrameSource s, {void Function()? onError}) {
    final result = <Object?>[];
    s
        .open(onFrame: (_) {}, onError: onError ?? () {})
        .then((_) => result.add(null), onError: result.add);
    return result;
  }

  testWidgets('abre y cierra', (tester) async {
    final c = _Controller();
    final s = source(c);
    final r = open(s);
    await wait(tester, 1);
    expect(r, [null]);
    s.close().ignore();
    s.close().ignore();
    await wait(tester, 1);
    expect((c.stopped, c.disposed), (1, 1));
  });

  testWidgets('initialize: 60 s y la fila avanza', (tester) async {
    final hung = _Controller()..initGate = Completer();
    final r = open(source(hung));
    await wait(tester, 58);
    expect(r, isEmpty);
    // Aún queda el plazo para soltarla.
    await wait(tester, 8);
    expect(r.single, isA<TimeoutException>());

    final good = _Controller();
    final s = source(good);
    var errors = 0;
    final r2 = open(s, onError: () => errors++);
    await wait(tester, 1);
    expect(r2, [null]);
    // El soltado tardío de la primera afecta a la nueva: se le avisa.
    hung.initGate!.complete();
    await wait(tester, 1);
    expect((hung.disposed, errors), (1, 1));
    s.close().ignore();
    await wait(tester, 1);
    expect(good.disposed, 1);
  });

  testWidgets('startImageStream: 8 s, libera y deja reabrir', (tester) async {
    final hung = _Controller()..streamGate = Completer();
    final r = open(source(hung));
    await wait(tester, 7);
    expect(r, isEmpty);
    await wait(tester, 2);
    expect(r.single, isA<TimeoutException>());
    expect(hung.disposed, 1);
    final s = source(_Controller());
    final r2 = open(s);
    await wait(tester, 1);
    expect(r2, [null]);
    s.close().ignore();
    await wait(tester, 1);
  });

  testWidgets('un dispose colgado no detiene la fila', (tester) async {
    final hung = _Controller()..disposeGate = Completer();
    final s = source(hung);
    open(s);
    await wait(tester, 1);
    s.close().ignore();
    await wait(tester, 5);
    final next = source(_Controller());
    final r = open(next);
    await wait(tester, 1);
    expect(r, [null]);
    next.close().ignore();
    await wait(tester, 1);
  });

  testWidgets('permiso negado', (tester) async {
    final c = _Controller()
      ..initError = CameraException('CameraAccessDenied', '');
    final r = open(source(c));
    await wait(tester, 1);
    expect(r.single, isA<CameraPermissionDenied>());
    expect(c.disposed, 1);
  });

  testWidgets('tras vencer el plazo, Reintentar funciona', (tester) async {
    final controllers = [
      _Controller()..streamGate = Completer(),
      _Controller(),
    ];
    final all = [...controllers];
    final monitor = CameraDistanceMonitor(
      device: FakeDevice(),
      source: () => source(controllers.removeAt(0)),
      detector: _NoDetector.new,
    );
    monitor.start().ignore();
    await wait(tester, 10);
    expect(monitor.status, DistanceStatus.error);
    monitor.start().ignore();
    await wait(tester, 1);
    expect(monitor.status, DistanceStatus.starting);
    expect(all[1].streaming, isTrue);
    monitor.dispose();
    await wait(tester, 1);
    expect([for (final c in all) c.disposed], [1, 1]);
  });
}
