import 'dart:async';

import 'package:eye_manager/core/device_service.dart';
import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/features/calibration/domain/distance_estimator.dart';
import 'package:eye_manager/features/calibration/domain/ruler_adjustable.dart';

class FakeDevice extends DeviceService {
  FakeDevice({this.ratio, this.optics = const FrontCameraOptics(2.76, 3.65)});
  double? ratio;
  FrontCameraOptics? optics;
  double applied = -1;

  /// Brillo máximo que el sistema deja aplicar.
  double maxBrightness = 1;
  bool brightnessThrows = false;
  bool luxThrows = false;
  double? initialLux = 300;
  List<String> filters = [];
  bool filtersThrow = false;
  int filterReads = 0;
  int brightnessSets = 0;

  /// Suscripciones de luz abiertas ahora, y el máximo simultáneo.
  int luxOpen = 0, luxMax = 0;
  int settingsOpened = 0;
  bool saveThrows = false;
  StreamController<double>? lux$;

  @override
  Future<FrontCameraOptics?> frontCameraOptics() async => optics;
  @override
  Future<double?> loadFocalRatio() async => ratio;
  @override
  Future<void> saveFocalRatio(double? r) async {
    if (saveThrows) throw StateError('prefs');
    ratio = r;
  }

  @override
  Future<void> setBrightness(double value) async {
    brightnessSets++;
    if (brightnessThrows) throw StateError('brillo');
    applied = value > maxBrightness ? maxBrightness : value;
  }

  @override
  Future<double> brightness() async {
    if (brightnessThrows) throw StateError('brillo');
    return applied;
  }

  @override
  Future<List<String>> displayFilters() async {
    filterReads++;
    if (filtersThrow) throw StateError('filtros');
    return filters;
  }

  @override
  Future<void> openAppSettings() async => settingsOpened++;

  @override
  Stream<double> lux() {
    if (luxThrows) return Stream.error(StateError('no_sensor'));
    final c = lux$ = StreamController<double>(
      onListen: () {
        if (++luxOpen > luxMax) luxMax = luxOpen;
      },
      onCancel: () => luxOpen--,
    );
    if (initialLux != null) c.add(initialLux!);
    return c.stream;
  }
}

class FakeMonitor extends DistanceMonitor implements RulerAdjustable {
  FakeMonitor([this.status = DistanceStatus.starting, this.distanceCm]);
  @override
  DistanceStatus status;
  @override
  double? distanceCm;
  int starts = 0, stops = 0, disposes = 0, resets = 0;
  double? saved;

  void emit(DistanceStatus s, [double? cm]) {
    status = s;
    distanceCm = cm;
    notifyListeners();
  }

  @override
  Future<void> start() async {
    starts++;
    notifyListeners();
  }

  @override
  Future<void> stop() async => stops++;
  @override
  void dispose() {
    disposes++;
    super.dispose();
  }

  @override
  EyeSample? eyes;
  @override
  bool needsCalibration = false;
  @override
  bool rulerAdjusted = false;
  bool accepts = true;
  @override
  bool acceptsFocalRatio(double ratio) => accepts;
  @override
  Future<bool> saveFocalRatio(double ratio) async {
    saved = ratio;
    return true;
  }

  @override
  Future<bool> resetFocalRatio() async {
    resets++;
    return true;
  }
}
