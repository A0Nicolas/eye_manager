import 'dart:typed_data';

import '../domain/distance_estimator.dart';

/// Fotograma NV21 sin procesar.
class CameraFrame {
  const CameraFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.rotation,
  });
  final Uint8List bytes;
  final int width;
  final int height;
  final int bytesPerRow;

  /// Grados que hay que girar la imagen para verla derecha.
  final int rotation;
}

class CameraPermissionDenied implements Exception {
  const CameraPermissionDenied();
}

/// Cámara frontal. Se usa una instancia por apertura.
abstract class FrameSource {
  /// Lanza [CameraPermissionDenied] si no hay permiso.
  Future<void> open({
    required void Function(CameraFrame frame) onFrame,
    required void Function() onError,
  });
  Future<void> close();
}

/// Detector de ojos. Se usa una instancia por apertura.
abstract class EyeDetector {
  /// null si no hay un rostro con los dos ojos.
  Future<FaceSample?> detect(CameraFrame frame);
  Future<void> close();
}

/// NV21 contiguo (Y seguido de VU, sin relleno), de width×height×3/2 bytes.
///
/// camera_android_camerax 0.7.6 ya quita el relleno por fila en
/// ImageProxyUtils.planesToNV21 e informa bytesPerRow == width, pero reserva
/// el búfer con el tamaño del plano Y con relleno: sobran bytes al final.
/// También se admite un stride mayor que el ancho. Lanza [FormatException] si
/// faltan datos.
Uint8List packNv21(CameraFrame f) {
  final size = f.width * f.height * 3 ~/ 2;
  final b = f.bytes;
  if (f.bytesPerRow <= f.width) {
    if (b.length == size) return b;
    if (b.length < size) throw const FormatException('NV21 incompleto');
    return Uint8List.sublistView(b, 0, size);
  }
  final rows = f.height * 3 ~/ 2;
  // La última fila puede venir sin su relleno.
  if (b.length < f.bytesPerRow * (rows - 1) + f.width) {
    throw const FormatException('NV21 incompleto');
  }
  final out = Uint8List(size);
  for (var y = 0; y < rows; y++) {
    out.setRange(y * f.width, (y + 1) * f.width, b, y * f.bytesPerRow);
  }
  return out;
}
