import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/features/acuity/presentation/distance_guard.dart';
import 'package:flutter_test/flutter_test.dart';

/// Monitor falso: estado y distancia se fijan a mano.
class _Monitor extends DistanceMonitor {
  DistanceStatus _status = DistanceStatus.ok;
  double? _cm = 40;

  @override
  DistanceStatus get status => _status;
  @override
  double? get distanceCm => _cm;

  void set(DistanceStatus status, [double? cm]) {
    _status = status;
    _cm = cm;
    notifyListeners();
  }

  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

class _Harness {
  _Harness({bool monocular = true, bool demo = false}) {
    guard = DistanceGuard(
      monitor: monitor,
      demo: demo,
      monocular: monocular,
      onPause: pauses.add,
      onUnwatched: () => unwatched++,
      onReturn: () => returns++,
    )..active = true;
  }
  final monitor = _Monitor();
  final pauses = <PauseCause>[];
  var unwatched = 0;
  var returns = 0;
  late final DistanceGuard guard;
}

_Harness _make(
  WidgetTester tester, {
  bool monocular = true,
  bool demo = false,
}) {
  final h = _Harness(monocular: monocular, demo: demo);
  addTearDown(h.guard.dispose);
  return h;
}

const _ms = Duration(milliseconds: 1);

void main() {
  test('constantes del modo monocular', () {
    expect(DistanceGuard.monocularPauseDelay, const Duration(seconds: 3));
    expect(DistanceGuard.monocularTolerance, 0.25);
  });

  group('monocular', () {
    testWidgets('oscilación rápida dentro y fuera no pausa', (tester) async {
      final h = _make(tester);
      for (var i = 0; i < 20; i++) {
        h.monitor.set(DistanceStatus.tooFar, 60);
        await tester.pump(const Duration(milliseconds: 500));
        h.monitor.set(DistanceStatus.ok, 40);
        await tester.pump(const Duration(milliseconds: 200));
      }
      for (var i = 0; i < 10; i++) {
        h.monitor.set(DistanceStatus.tooClose, 22);
        await tester.pump(const Duration(seconds: 1));
        h.monitor.set(DistanceStatus.noFace);
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(h.pauses, isEmpty);
    });

    for (final (status, cm) in [
      (DistanceStatus.tooFar, 50.1),
      (DistanceStatus.tooFar, 70.0),
      (DistanceStatus.tooClose, 29.9),
      (DistanceStatus.tooClose, 15.0),
    ]) {
      testWidgets('$status a $cm cm durante 3 s pausa', (tester) async {
        final h = _make(tester);
        h.monitor.set(status, cm);
        expect(h.guard.acceptsAnswers, isFalse);
        await tester.pump(DistanceGuard.monocularPauseDelay - _ms);
        expect(h.pauses, isEmpty);
        await tester.pump(_ms);
        expect(h.pauses, [PauseCause.distance]);
        // Ya no vigila tras pausar.
        await tester.pump(const Duration(seconds: 10));
        expect(h.pauses, hasLength(1));
      });
    }

    for (final (status, cm) in [
      (DistanceStatus.tooFar, 50.0),
      (DistanceStatus.tooFar, 46.0),
      (DistanceStatus.tooClose, 30.0),
      (DistanceStatus.tooClose, 33.0),
    ]) {
      testWidgets('$status a $cm cm (dentro de ±25 %) no pausa', (
        tester,
      ) async {
        final h = _make(tester);
        h.monitor.set(status, cm);
        await tester.pump(const Duration(seconds: 10));
        expect(h.pauses, isEmpty);
        expect(h.guard.acceptsAnswers, isTrue);
      });
    }

    testWidgets('fuera de rango sin distancia medida no pausa', (tester) async {
      final h = _make(tester);
      for (final s in [DistanceStatus.tooFar, DistanceStatus.tooClose]) {
        h.monitor.set(s);
        await tester.pump(const Duration(seconds: 5));
        expect(h.guard.acceptsAnswers, isTrue);
      }
      expect(h.pauses, isEmpty);
    });

    testWidgets('el tiempo se reinicia al volver a ±25 %', (tester) async {
      final h = _make(tester);
      h.monitor.set(DistanceStatus.tooFar, 60);
      await tester.pump(const Duration(milliseconds: 2900));
      h.monitor.set(DistanceStatus.tooFar, 45);
      await tester.pump(const Duration(milliseconds: 50));
      h.monitor.set(DistanceStatus.tooFar, 60);
      await tester.pump(const Duration(milliseconds: 2900));
      expect(h.pauses, isEmpty);
      // De lejos a cerca, ambos fuera de ±25 %: el tiempo sigue corriendo.
      h.monitor.set(DistanceStatus.tooClose, 20);
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.pauses, [PauseCause.distance]);
    });

    for (final s in [DistanceStatus.noFace, DistanceStatus.faceTurned]) {
      testWidgets('$s se registra sin pausar', (tester) async {
        final h = _make(tester);
        h.monitor.set(s);
        await tester.pump(const Duration(seconds: 10));
        expect(h.pauses, isEmpty);
        expect(h.unwatched, greaterThan(0));
        expect(h.guard.acceptsAnswers, isTrue);
      });
    }

    testWidgets('acercarse hasta perder el rostro no pausa; al volver avisa', (
      tester,
    ) async {
      final h = _make(tester);
      h.monitor.set(DistanceStatus.tooClose, 20);
      await tester.pump(const Duration(seconds: 1));
      h.monitor.set(DistanceStatus.noFace);
      await tester.pump(const Duration(seconds: 10));
      expect(h.pauses, isEmpty);
      expect(h.returns, 0);
      h.monitor.set(DistanceStatus.ok, 40);
      expect(h.returns, 1);
    });

    testWidgets('la cámara en error sigue pausando a los 0,8 s', (
      tester,
    ) async {
      final h = _make(tester);
      h.monitor.set(DistanceStatus.error);
      await tester.pump(DistanceGuard.pauseDelay - _ms);
      expect(h.pauses, isEmpty);
      await tester.pump(_ms);
      expect(h.pauses, [PauseCause.unmeasured]);
    });

    testWidgets('en demo no pausa nunca por distancia', (tester) async {
      final h = _make(tester, demo: true);
      h.monitor.set(DistanceStatus.tooFar, 80);
      await tester.pump(const Duration(seconds: 10));
      expect(h.pauses, isEmpty);
      expect(h.guard.acceptsAnswers, isTrue);
    });

    testWidgets('inactivo no pausa', (tester) async {
      final h = _make(tester);
      h.guard.active = false;
      h.monitor.set(DistanceStatus.tooFar, 80);
      await tester.pump(const Duration(seconds: 10));
      expect(h.pauses, isEmpty);
    });
  });

  group('binocular sin cambios', () {
    for (final s in [DistanceStatus.tooFar, DistanceStatus.tooClose]) {
      testWidgets('$s pausa a los 0,8 s aunque la medida esté cerca', (
        tester,
      ) async {
        final h = _make(tester, monocular: false);
        h.monitor.set(s, 44);
        expect(h.guard.acceptsAnswers, isFalse);
        await tester.pump(DistanceGuard.pauseDelay - _ms);
        expect(h.pauses, isEmpty);
        await tester.pump(_ms);
        expect(h.pauses, [PauseCause.distance]);
      });
    }

    testWidgets('acercarse hasta perder el rostro pausa', (tester) async {
      final h = _make(tester, monocular: false);
      h.monitor.set(DistanceStatus.tooClose, 20);
      await tester.pump(const Duration(milliseconds: 400));
      h.monitor.set(DistanceStatus.noFace);
      expect(h.guard.acceptsAnswers, isFalse);
      await tester.pump(const Duration(milliseconds: 400));
      expect(h.pauses, [PauseCause.distance]);
    });

    testWidgets('sin rostro no pausa; volver antes de tiempo avisa', (
      tester,
    ) async {
      final h = _make(tester, monocular: false);
      h.monitor.set(DistanceStatus.noFace);
      await tester.pump(const Duration(seconds: 3));
      expect(h.pauses, isEmpty);
      expect(h.unwatched, greaterThan(0));
      h.monitor.set(DistanceStatus.tooFar, 60);
      await tester.pump(const Duration(milliseconds: 500));
      h.monitor.set(DistanceStatus.ok, 40);
      expect(h.returns, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(h.pauses, isEmpty);
    });
  });
}
