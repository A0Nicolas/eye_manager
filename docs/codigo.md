# Guía del código

Rutas relativas a `lib/`.

## Arranque

`main.dart` → `EyeManagerApp` (`app/app.dart`) → `HomeScreen` → `SessionFlow` (`app/session_flow.dart`).

## `core/`

| Archivo | Contenido |
|---|---|
| `models.dart` | `Eye`, `Protocol` y los resultados de cada prueba y de la sesión |
| `distance.dart` | `DistanceStatus` y el contrato `DistanceMonitor` |
| `device_service.dart` | `DeviceService`, `ScreenMetrics` y `FrontCameraOptics` |

## `features/calibration/`

| Archivo | Responsabilidad |
|---|---|
| `domain/distance_estimator.dart` | Valida rostros y calcula la distancia |
| `domain/lux_filter.dart` | Mediana corta de la luz |
| `domain/median.dart` | Mediana |
| `domain/ruler_adjustable.dart` | Contrato del ajuste con regla |
| `data/frame.dart` | Contratos de cámara y detector; empaquetado NV21 |
| `data/plugin_sources.dart` | Adaptadores de `camera` y ML Kit |
| `data/camera_distance_monitor.dart` | Ciclo de vida de la cámara y publicación de la distancia |
| `presentation/calibration_screen.dart` | Distancia, luz, brillo y modo demo |
| `presentation/distance_check_view.dart` | Comprobación antes de cada medición |
| `presentation/ruler_adjust_screen.dart` | Ajuste con regla a 40 cm |
| `presentation/lux_watcher.dart` | Suscripción al sensor e indicador de luz |
| `presentation/hold.dart` | Condición mantenida en el tiempo |
| `presentation/camera_problem.dart` | Aviso de problema de cámara |
| `presentation/confirm_dialog.dart` | Diálogo de confirmación |

Distancia en cm, con `ratio` = focal / lado largo del sensor:

```text
distancia = ratio × ladoLargoPx × 6,3 / separaciónOjosPx
```

Una muestra con el rostro girado vacía la ventana, y un cambio de resolución también, porque los píxeles dejan de ser comparables.

## `features/acuity/`

| Archivo | Responsabilidad |
|---|---|
| `domain/acuity.dart` | Tamaño del optotipo, orientaciones, escalera y Snellen |
| `presentation/acuity_screen.dart` | Prueba de un ojo |
| `presentation/distance_guard.dart` | Vigilancia y pausa |
| `presentation/landolt_c.dart` | Dibujo del optotipo |

```text
diámetroPx = 2 × 400 × tan(5′ / 2) × 10^(décimas / 10) × dpi / 25,4
```

`OrientationSequence` no permite más de dos orientaciones iguales seguidas. Tras una interrupción nunca se repite el optotipo mostrado.

## `features/refraction/`

| Archivo | Responsabilidad |
|---|---|
| `domain/refraction.dart` | Horas y rótulos del dial |
| `presentation/refraction_screen.dart` | Dial y duocromática de un ojo |
| `presentation/stimuli.dart` | Dibujo de los estímulos |

## `features/color_vision/`

| Archivo | Responsabilidad |
|---|---|
| `domain/color_exam.dart` | Orden, puntaje y tipo |
| `domain/plates.dart` | Especificación y generación de láminas |
| `domain/color_math.dart` | RGB lineal, LMS, L\*a\*b\* y simulación de dicromacia (Viénot 1999) |
| `domain/digits.dart` | Geometría propia de los dígitos |
| `presentation/color_test_screen.dart` | Flujo y tiempo de respuesta |
| `presentation/plate_view.dart` | Dibujo de la lámina |

Generación (`Plate.generate`):

1. Coloca los puntos sin mirar la figura, para que posición y tamaño no la delaten.
2. Asigna cada punto a fondo o figura según la geometría del dígito.
3. Reparte brillo y azul por cuantiles, con igual distribución en cada grupo.
4. Calcula el color de cada punto según su grupo.

El límite de 3 s empieza después de pintar la lámina, no al solicitarla. Si una interrupción ocurre con la lámina a la vista, se cambia por otra.

## `features/interpretation/` y `features/result/`

| Archivo | Responsabilidad |
|---|---|
| `interpretation/domain/interpretation.dart` | `interpret()`: hallazgos, validez, recomendación, avisos y límites |
| `result/presentation/result_screen.dart` | Presentación del resultado |

## `design/`

| Archivo | Contenido |
|---|---|
| `tokens.dart`, `theme.dart` | Tokens y tema |
| `buttons.dart`, `inputs.dart` | Botones, teclado, flechas, cuenta atrás y opciones |
| `surfaces.dart`, `scales.dart` | Tarjetas, avisos y escalas de resultado |
| `flow.dart` | Estructura de pantallas y progreso |
| `distance_meter.dart` | Medidor de distancia |
| `illustrations.dart` | Ilustraciones dibujadas |

## Pruebas

`test/` sigue los módulos: dominio (`*_domain_test.dart`, `domain_test.dart`, `interpretation_test.dart`, parte de `refraction_test.dart`), widgets (`*_screen_test.dart`, `screens_test.dart`, `design_test.dart`), monitor y plugins (`monitor_test.dart`, `plugin_source_test.dart`) y flujo (`session_flow_test.dart`).

Se apoyan en fakes escritos a mano, sin biblioteca de mocks, y en reloj, azar y fábricas inyectados.

## Cómo extender

**Nueva prueba:** reglas en `features/<nombre>/domain/`, resultado inmutable y su campo en `core/models.dart`, pantalla con `onDone` y `onExit`, etapa en `SessionFlow`, y sus reglas en `complete` e `interpret()`.

**Otro detector:** implementar `EyeDetector` y pasarlo como `detector` a `CameraDistanceMonitor`.

**Persistencia:** definir un contrato de repositorio e inyectarlo en `SessionFlow`, que recibe el último resultado antes de mostrar la pantalla final.
