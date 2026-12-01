import 'dart:async';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../domain/distance_estimator.dart';
import 'frame.dart';

/// Cámara frontal con el plugin `camera`, en NV21 y 1280×720.
class PluginFrameSource implements FrameSource {
  PluginFrameSource({
    this._listCameras = availableCameras,
    this._newController = _controllerFor,
  });
  final Future<List<CameraDescription>> Function() _listCameras;
  final CameraController Function(CameraDescription) _newController;

  static CameraController _controllerFor(CameraDescription camera) =>
      CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );

  static const listTimeout = Duration(seconds: 8);

  /// Incluye el tiempo que el usuario tarda en responder al permiso.
  static const initTimeout = Duration(seconds: 60);
  static const streamTimeout = Duration(seconds: 8);
  static const releaseTimeout = Duration(seconds: 4);

  /// El plugin comparte una sola cámara: cerrar una sesión anterior mientras
  /// se abre otra cerraría la nueva. Apertura y cierre van en fila, y todos
  /// los pasos tienen límite para que la fila siempre avance.
  static Future<void>? _queue;
  static Future<void> _enqueue(Future<void> Function() job) {
    final r = _queue?.then((_) => job()) ?? job();
    late final Future<void> tail;
    tail = r.then((_) {}, onError: (_) {}).whenComplete(() {
      // Fila vacía: el siguiente no tiene que esperar a nadie.
      if (identical(_queue, tail)) _queue = null;
    });
    _queue = tail;
    return r;
  }

  /// Sesión abierta o abriéndose.
  static PluginFrameSource? _current;

  CameraController? _controller;
  VoidCallback? _onValue;
  void Function()? _onError;

  @override
  Future<void> open({
    required void Function(CameraFrame frame) onFrame,
    required void Function() onError,
  }) => _enqueue(() async {
    _current = this;
    _onError = onError;
    try {
      final camera = (await _listCameras().timeout(listTimeout)).firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => throw CameraException('noFront', 'Sin cámara frontal'),
      );
      final c = _controller = _newController(camera);
      await c.initialize().timeout(initTimeout);
      String? lastError;
      c.addListener(
        _onValue = () {
          final e = c.value.errorDescription;
          if (e != null && e != lastError) onError();
          lastError = e;
        },
      );
      // App fija en vertical: la rotación es la orientación del sensor (270).
      final rotation = camera.sensorOrientation;
      await c
          .startImageStream((image) {
            // Puede llegar tarde, tras vencer el plazo.
            if (_controller != c) return;
            if (image.planes.length != 1) return onError();
            final p = image.planes.first;
            onFrame(
              CameraFrame(
                bytes: p.bytes,
                width: image.width,
                height: image.height,
                bytesPerRow: p.bytesPerRow,
                rotation: rotation,
              ),
            );
          })
          .timeout(streamTimeout);
    } on CameraException catch (e) {
      await _release();
      if (e.code.startsWith('CameraAccess')) {
        throw const CameraPermissionDenied();
      }
      rethrow;
    } catch (_) {
      await _release();
      rethrow;
    }
  });

  @override
  Future<void> close() => _enqueue(_release);

  Future<void> _release() async {
    if (identical(_current, this)) _current = null;
    final c = _controller;
    _controller = null;
    if (c == null) return;
    if (_onValue != null) c.removeListener(_onValue!);
    // Si no llegó a abrirse, el plugin falla al soltarla: no hay nada más que
    // liberar.
    try {
      if (c.value.isStreamingImages) {
        await c.stopImageStream().timeout(releaseTimeout);
      }
    } catch (_) {}
    var late = false;
    final disposing = c.dispose().then((_) {}, onError: (_) {}).then((_) {
      // dispose espera a initialize. Si termina fuera de plazo, el plugin
      // suelta también la cámara de la sesión nueva: hay que avisarle.
      if (late) _current?._onError?.call();
    });
    await disposing.timeout(
      releaseTimeout,
      onTimeout: () {
        late = true;
      },
    );
  }
}

/// Ojos con ML Kit, sin clasificación ni contornos. El modo accurate es el
/// único que garantiza el giro lateral (yaw).
class MlKitEyeDetector implements EyeDetector {
  final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      performanceMode: FaceDetectorMode.accurate,
      minFaceSize: 0.15,
    ),
  );

  @override
  Future<FaceSample?> detect(CameraFrame f) async {
    final rotation = InputImageRotationValue.fromRawValue(f.rotation);
    if (rotation == null) throw StateError('rotación ${f.rotation}');
    final faces = await _detector.processImage(
      InputImage.fromBytes(
        bytes: packNv21(f),
        metadata: InputImageMetadata(
          size: Size(f.width.toDouble(), f.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: f.width,
        ),
      ),
    );
    if (faces.isEmpty) return null;
    // El rostro más grande es el más cercano: el estudiante.
    final face = faces.reduce(
      (a, b) => a.boundingBox.width >= b.boundingBox.width ? a : b,
    );
    final l = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final r = face.landmarks[FaceLandmarkType.rightEye]?.position;
    if (l == null || r == null) return null;
    return FaceSample(
      eyeDistancePx: l.distanceTo(r),
      longSidePx: (f.width > f.height ? f.width : f.height).toDouble(),
      yaw: face.headEulerAngleY,
      pitch: face.headEulerAngleX,
      roll: face.headEulerAngleZ,
    );
  }

  @override
  Future<void> close() => _detector.close();
}
