/// Dónde está la API propia.
///
/// Se define al compilar: `--dart-define=API_URL=https://<api>`. Sin valor,
/// la app funciona como antes: sin cuenta, solo en el teléfono y sin enviar
/// nada.
class ApiConfig {
  const ApiConfig(this.rawUrl);

  /// La de esta compilación.
  static const ApiConfig fromEnvironment = ApiConfig(
    String.fromEnvironment('API_URL'),
  );

  /// Sin API: solo local.
  static const ApiConfig disabled = ApiConfig('');

  final String rawUrl;

  bool get enabled => baseUrl.isNotEmpty;

  /// URL base sin espacios ni barra final (contrato: "sin barra final").
  String get baseUrl {
    var url = rawUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }
}
