# Arquitectura

Aplicación Flutter **organizada por funcionalidad** (*feature-first*), con **capas dentro de cada módulo** y un coordinador central de la sesión. Sin backend ni paquetes de gestión de estado o de inyección de dependencias: usa `StatefulWidget`, `ChangeNotifier` y parámetros de constructor.

## Vista general

```mermaid
flowchart TD
  APP["app/: EyeManagerApp y SessionFlow"] --> F["features/*/presentation"]
  APP --> DATA["calibration/data"]
  F --> DOM["features/*/domain"]
  F --> DES["design/"]
  F --> CORE["core/"]
  DATA --> DOM
  DATA --> CORE
  DATA --> PLUG["camera y ML Kit"]
  DOM --> CORE
  DES --> CORE
  CORE --> KT["MainActivity.kt"]
```

Las flechas son dependencias, salvo la última, que es comunicación por canales de plataforma.

## Capas

| Capa | Contenido | Restricción |
|---|---|---|
| `app/` | Arranque y coordinación de la sesión | La única que monta las pantallas de los módulos |
| `presentation/` | Widgets, temporizadores y reacción a eventos | Obtiene la distancia por el contrato `DistanceMonitor`, sin importar `data/` |
| `domain/` | Reglas, cálculos y algoritmos | Dart puro: no importa Flutter ni plugins |
| `data/` | Cámara y ML Kit | Solo existe en calibración; aísla los plugins |
| `design/` | Tokens y componentes | Compartida por todas las pantallas |
| `core/` | Modelos, contratos y puente nativo | No depende de ninguna otra capa |

`core/` no es del todo Dart puro: `models.dart` sí, pero `distance.dart` y `device_service.dart` importan Flutter.

## Módulos

| Módulo | `domain/` | `data/` | `presentation/` |
|---|---|---|---|
| calibration | Sí | Sí | Sí |
| acuity | Sí | – | Sí |
| refraction | Sí | – | Sí |
| color_vision | Sí | – | Sí |
| interpretation | Sí | – | – |
| result | – | – | Sí |
| home | – | – | Un solo archivo, sin subcarpetas |

Dependencias entre módulos:

- `refraction` usa `DistanceGuard`, `landolt_c.dart` y el dominio de `acuity`.
- `result` usa el dominio de `acuity` y de `interpretation`.

## Flujo de la sesión

```mermaid
stateDiagram-v2
  [*] --> calibration
  calibration --> acuityRight
  acuityRight --> acuityLeft
  acuityLeft --> refractionRight
  refractionRight --> refractionLeft
  refractionLeft --> colorCheck
  colorCheck --> color
  color --> result
  result --> [*]
```

`SessionFlow` crea el monitor de distancia y la sesión, recibe el resultado de cada pantalla por callback y avanza. `_go` ignora cualquier transición que repita o retroceda. Se apaga la cámara al entrar en `color`.

## Modelo de datos

```mermaid
classDiagram
  SessionResult o-- "0..1" CalibrationResult
  SessionResult o-- "0..2" AcuityResult
  SessionResult o-- "0..2" RefractionResult
  SessionResult o-- "0..1" ColorResult
  class SessionResult {
    +String code
    +DateTime date
    +bool complete
    +bool valid
  }
  class CalibrationResult {
    +double? distanceCm
    +double? lux
    +double? brightness
    +bool demo
    +bool conditionsMet
    +bool valid
  }
  class AcuityResult {
    +Eye eye
    +int? logMarTenths
    +bool faceLost
    +int distancePauses
    +bool reduced
  }
  class RefractionResult {
    +Eye eye
    +int? dialClockHour
    +DuochromeAnswer duochrome
  }
  class ColorResult {
    +int correct
    +int total
    +int timeouts
    +ColorType? type
    +ColorOutcome outcome
  }
```

Los cuatro resultados son inmutables; `SessionResult` es mutable y acumula. Vive en memoria: no hay persistencia. Las agudezas son décimas enteras de LogMAR para no comparar números de coma flotante.

## Medición de la distancia

```mermaid
sequenceDiagram
  participant C as FrameSource
  participant M as CameraDistanceMonitor
  participant D as EyeDetector
  participant E as DistanceEstimator
  participant UI as Pantalla
  C->>M: fotograma NV21
  M->>D: detect(frame)
  D-->>M: FaceSample o null
  M->>E: add(muestra, instante)
  E-->>M: accepted, turned o invalid
  M->>E: distanceCm (mediana)
  M-->>UI: notifyListeners()
```

## Código nativo

`MainActivity.kt` se usa a través de `DeviceService`:

| Canal | Uso |
|---|---|
| `eye_manager/device` (MethodChannel) | `screenMetrics`, `frontCamera`, `setBrightness`, `getBrightness`, `displayFilters`, `keepScreenOn`, `openAppSettings`, `loadFocalRatio`, `saveFocalRatio` |
| `eye_manager/light` (EventChannel) | Sensor de luz, en lux |

El ajuste focal con regla se guarda en `SharedPreferences`.

## Decisiones

| Decisión | Motivo | Coste |
|---|---|---|
| Flutter en lugar de Kotlin y Compose, que preveía la planificación | Se partió del proyecto Flutter existente | Puente nativo para sensores y brillo |
| Estado sin paquetes externos | Un solo flujo lineal | Parte de la lógica de interacción queda en los `State` |
| Canal nativo propio | Evita varios plugins | Código Kotlin que mantener |
| Dominio en Dart puro | Pruebas sin dispositivo | Más archivos |
| Todo local | Privacidad | Sin historial ni respaldo |
