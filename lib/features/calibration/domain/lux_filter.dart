import 'median.dart';

/// Mediana corta de la luz ambiental.
class LuxFilter {
  LuxFilter({this.size = 5, this.minSamples = 3});
  final int size;
  final int minSamples;
  final _window = <double>[];

  void add(double lux) {
    if (!lux.isFinite || lux < 0) return;
    _window.add(lux);
    if (_window.length > size) _window.removeAt(0);
  }

  /// null mientras no haya muestras suficientes.
  double? get lux => _window.length < minSamples ? null : median(_window);

  void clear() => _window.clear();
}
