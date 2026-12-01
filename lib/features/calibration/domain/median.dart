/// Mediana de [values]; null si está vacía.
double? median(Iterable<double> values) {
  final s = values.toList()..sort();
  if (s.isEmpty) return null;
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}
