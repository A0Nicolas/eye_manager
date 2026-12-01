# Desarrollo

## Entorno

Flutter 3.50.1, Dart 3.14.0, AGP 9.3.1, Kotlin 2.4.20 y Gradle 9.5. Teléfono de prueba: SM A075M, Android 16 (API 36), 720×1600, 260 dpi.

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d <id-del-dispositivo>            # debug
flutter run --release -d <id-del-dispositivo>  # release: ver la sección siguiente
```

`flutter devices` muestra el identificador.

## Cámara y R8 en release

**Problema abierto en el commit documentado.** En release, R8 elimina los constructores de `CommonComponentRegistrar`, `VisionCommonRegistrar` y `FaceRegistrar`, que ML Kit invoca por reflexión. La detección de rostros falla aunque el permiso de cámara esté concedido.

Solución probada: en `android/app/build.gradle.kts`, dentro de `release`:

```kotlin
release {
    signingConfig = signingConfigs.getByName("debug")
    isMinifyEnabled = false
    isShrinkResources = false
}
```

Ese cambio **no está aplicado** en el código: se revirtió durante el desarrollo.

| APK release (1 dic 2026) | Luz | Constructores de ML Kit | Situación |
|---|---|---|---|
| 00:24 | 200 a 500 lx | Presentes | Instalado; según el usuario, la cámara funciona |
| 15:24 | 150 a 450 lx (deducido de la fecha del código) | **Ausentes** (comprobado en el DEX) | Compilado, no instalado al redactar esto |

La compilación debug no aplica esta reducción. La de release se firma con la clave debug: no sirve como APK final.

## Dónde cambiar parámetros

| Parámetro | Archivo |
|---|---|
| Rango de luz, distancia y brillo | `lib/core/models.dart` (`Protocol`) |
| Mediana de la luz | `lib/features/calibration/domain/lux_filter.dart` |
| Frecuencia de la luz | `lib/features/calibration/presentation/lux_watcher.dart` |
| Permanencia en calibración | `lib/features/calibration/presentation/calibration_screen.dart` |
| Permanencia en comprobaciones de distancia | `lib/features/calibration/presentation/distance_check_view.dart` |
| Optotipos por línea y aciertos | `lib/features/acuity/domain/acuity.dart` |
| Láminas y tiempo por respuesta | `lib/features/color_vision/domain/color_exam.dart` |
| Umbrales de color | `lib/core/models.dart` (`ColorResult`) |

Al cambiar el rango de luz hay que actualizar los valores límite en `test/calibration/` y `test/interpretation/`.

## Otros problemas conocidos

- **Kotlin incremental:** `kotlin.incremental=false` en `android/gradle.properties`, porque fallaba con la caché de paquetes y el proyecto en discos distintos.
- **Prueba alterada por error:** al cambiar la luz se modificaron también dos entradas de `test/calibration/domain_test.dart` (líneas 150 y 152) ajenas a ella: distancias entre ojos en px que pasaron de `200.0` a `150.0`. Las pruebas pasan, pero conviene restaurarlas.
- **`README.md` de la raíz:** sigue siendo el de la plantilla de Flutter.
