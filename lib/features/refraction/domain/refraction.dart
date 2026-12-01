/// Refracción (Dart puro).
library;

/// Líneas del dial por su hora menor, 1..6.
const dialHours = [1, 2, 3, 4, 5, 6];

/// Rótulo de la línea: 1 → "1-7", 6 → "6-12".
String dialLineLabel(int hour) => '$hour-${hour + 6}';
