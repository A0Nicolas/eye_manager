# Arquitectura

La planificación preveía Kotlin, Jetpack Compose, CameraX y Room. El prototipo usa **Flutter** y todavía no guarda las evaluaciones.

## Estructura de `lib/`

| Carpeta | Responsabilidad |
|---|---|
| `app/` | Aplicación y `SessionFlow`, que recorre las etapas |
| `core/` | Modelos, protocolo, contrato de distancia y canal nativo |
| `design/` | Tokens, tema y componentes de interfaz |
| `features/home/` | Inicio |
| `features/calibration/` | Cámara, distancia, luz, brillo y ajuste con regla |
| `features/acuity/` | Landolt-C, escalera LogMAR y vigilancia de distancia |
| `features/refraction/` | Dial astigmático y prueba duocromática |
| `features/color_vision/` | Generación de láminas, puntaje y tipo |
| `features/interpretation/` | Clasificador |
| `features/result/` | Pantalla de resultado |

Según el caso, cada módulo separa `domain/` (reglas en Dart puro), `data/` (plugins) y `presentation/` (widgets).

## Flujo

```mermaid
flowchart TD
  H[Inicio] --> C[Calibración]
  C --> AD[Agudeza, ojo derecho]
  AD --> AI[Agudeza, ojo izquierdo]
  AI --> RD[Refracción, ojo derecho]
  RD --> RI[Refracción, ojo izquierdo]
  RI --> D[Comprobación de distancia y luz]
  D --> V[Visión cromática]
  V --> R[Resultado]
```

- `SessionFlow` es dueño de la sesión y de la cámara, y al salir libera cámara y brillo. Las etapas solo avanzan.
- La cámara se detiene al empezar la prueba de color.
- Cada sesión tiene un código anónimo aleatorio `EM-XXXXXX`.
- `SessionResult` vive en memoria: **se pierde al salir de la sesión o cerrar la app**.
- Sin un dpi creíble (100 a 1000) no se puede comenzar.

## Código nativo

`MainActivity.kt` expone dos canales:

| Canal | Uso |
|---|---|
| `eye_manager/device` (MethodChannel) | `screenMetrics`, `frontCamera`, `setBrightness`, `getBrightness`, `displayFilters`, `keepScreenOn`, `openAppSettings`, `loadFocalRatio`, `saveFocalRatio` |
| `eye_manager/light` (EventChannel) | Sensor de luz, en lux |

El único dato que la aplicación guarda es el ajuste focal con regla (`SharedPreferences`).

## Dependencias principales

| Paquete | Versión en `pubspec.yaml` | Uso |
|---|---|---|
| `material_ui` | ^1.1.0 | Interfaz. No se usa `package:flutter/material.dart` |
| `camera` | 0.12.2 | Cámara frontal |
| `google_mlkit_face_detection` | 1.0.3 | Detección de rostro local |

## Privacidad

El manifiesto principal declara `CAMERA` y retira `INTERNET`, `RECORD_AUDIO`, el almacenamiento externo y el backend de telemetría de ML Kit. También fija `allowBackup="false"` y reglas de extracción de datos.
