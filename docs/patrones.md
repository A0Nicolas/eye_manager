# Patrones de diseño

Solo se listan patrones presentes en el código. Algunos son una variante simplificada del clásico; se indica en cada caso. Las rutas son relativas a `lib/`.

## Resumen

| Patrón | Tipo | Dónde |
|---|---|---|
| Adapter | Estructural | `PluginFrameSource`, `MlKitEyeDetector` |
| Facade | Estructural | `DeviceService` |
| Factory method (función inyectada) | Creacional | `CameraDistanceMonitor` |
| Constructores con nombre y de fábrica | Creacional | `PlateSpec`, `Plate.generate` |
| Inyección de dependencias | Creacional | Constructores de pantallas y servicios |
| Observer | Comportamiento | `DistanceMonitor`, `LuxWatcher` |
| Mediator / coordinador | Comportamiento | `SessionFlow` |
| Máquina de estados | Comportamiento | `SessionFlow` y las pantallas de prueba |
| Guard | Comportamiento | `DistanceGuard` |
| Reconciliación y sesiones | Concurrencia | `CameraDistanceMonitor` |
| Cola serializada | Concurrencia | `PluginFrameSource` |
| Value object | Dominio | Resultados, `AcuityStaircase`, `PlateSpec` |

## Adapter

`FrameSource` y `EyeDetector` (`calibration/data/frame.dart`) son los contratos de la aplicación. `PluginFrameSource` adapta el plugin `camera` y `MlKitEyeDetector` adapta ML Kit (`plugin_sources.dart`).

**Aporta:** el monitor no conoce los tipos de los plugins; para sustituirlos basta otra implementación.

## Facade

`DeviceService` (`core/device_service.dart`) ofrece métodos tipados y oculta nombres de canales, mapas y conversiones.

## Factory method e inyección de dependencias

El monitor recibe funciones que crean sus colaboradores y el reloj:

```dart
CameraDistanceMonitor({
  this.device = const DeviceService(),
  FrameSource Function()? source,
  EyeDetector Function()? detector,
  Duration Function()? clock,
}) : _newSource = source ?? PluginFrameSource.new,
     _newDetector = detector ?? MlKitEyeDetector.new {
```

Es la variante funcional del patrón: funciones en lugar de subclases. Necesita fábricas porque se usa una instancia nueva por cada apertura de la cámara.

La inyección es manual, por constructor. Las pantallas reciben `DistanceMonitor`, callbacks y, donde hace falta, `Random` o el reloj. `test/calibration/fakes.dart` aporta `FakeDevice` y `FakeMonitor`.

## Constructores con nombre y de fábrica

`PlateSpec.practice`, `.scored` y `.classification` (`color_vision/domain/plates.dart`) solo permiten combinaciones válidas. `Plate.generate(spec)` es un constructor `factory`: la misma semilla y especificación dan los mismos puntos, lo que permite comprobar las láminas en pruebas.

## Observer

- `DistanceMonitor` extiende `ChangeNotifier`; las pantallas y `DistanceGuard` se suscriben.
- El `EventChannel` de luz emite un `Stream`, que `LuxWatcher` escucha.
- `WidgetsBindingObserver` avisa de los cambios del ciclo de vida.
- `ValueNotifier` refresca el anillo de cuenta atrás.

`LuxWatcher` detiene al vigilante anterior al iniciar otro, porque el canal nativo admite un solo oyente.

## Mediator / coordinador

Las pantallas no se conocen entre sí. Cada una informa con `onDone` y `SessionFlow` (`app/session_flow.dart`) decide la siguiente:

```dart
onDone: (r) {
  _session.acuity[eye] = r;
  _go(next);
},
```

La comprobación de distancia se inyecta como función (`distanceCheck`): así agudeza y refracción la muestran sin importar el módulo de calibración.

## Máquina de estados

Variante con `enum` y `switch` exhaustivo, no una clase por estado. Si se añade un estado sin tratar, el `switch` de construcción no compila.

| Clase | Estados |
|---|---|
| `SessionFlow` | Las 8 etapas de la sesión; solo avanza |
| `AcuityScreen` | intro, practice, distance, test, paused, done |
| `RefractionScreen` | distance, dialIntro, dial, duoIntro, duo, paused, done |
| `ColorTestScreen` | instructions, practice, practiceDone, scored, classificationIntro, classification, done |

`AcuityStaircase` es una máquina de estados inmutable: `answer()` devuelve el siguiente estado sin modificar el actual.

```dart
AcuityStaircase answer({required bool correct})
```

## Guard

`DistanceGuard` (`acuity/presentation/distance_guard.dart`) vigila la distancia y el segundo plano mientras hay un estímulo, pausa la prueba y rechaza respuestas dadas fuera de rango. Lo reutilizan agudeza y refracción. `Hold` resuelve la regla complementaria: que una condición se mantenga cierto tiempo.

## Reconciliación y sesiones

Abrir y cerrar la cámara es asíncrono y puede solaparse con permisos, pausas y cierre. Los eventos no abren ni cierran directamente: cambian el **estado deseado**, y un único bucle acerca el real a él:

```dart
while (true) {
  if (_running && (!_shouldRun || _restart)) {
    await _close();
  } else if (!_running && _shouldRun) {
    await _open();
  } else {
    break;
  }
}
```

Cada apertura incrementa `_session`; una respuesta con un número antiguo se descarta. `ColorTestScreen` aplica la misma idea con `_turn`.

Complementos: una detección a la vez, intervalo mínimo de 150 ms, caducidad de la medida (1,2 s) y vigilante de fotogramas (5 s).

## Cola serializada

El plugin comparte una sola cámara. `PluginFrameSource._enqueue` encadena los `Future` de apertura y cierre, y cada paso tiene tiempo límite para que la cola avance.

## Value object e invariantes

Los resultados son inmutables y **derivan** sus conclusiones (`reduced`, `outcome`, `valid`) en vez de guardarlas, así no pueden contradecir los datos. `Protocol` concentra los límites de calibración.

`interpret(SessionResult)` es una **función pura**: la misma sesión produce siempre la misma interpretación.

## Interfaz

- **Design tokens:** colores, espacios, radios, sombras, movimiento y texto en `design/tokens.dart`.
- **Composición de widgets:** `FlowScaffold`, `TestScaffold` e `InstructionView` fijan la estructura y reciben el contenido.
- **Barrel file:** `design/design.dart` exporta todo el sistema.
- **Dibujo propio:** `CustomPainter` para láminas e ilustraciones; `RenderBox` para el Landolt-C y el dial, porque el primero necesita su posición global en pantalla.

## Principios SOLID

| Principio | Cómo se aplica |
|---|---|
| Responsabilidad única | Estimar, medir, vigilar y mostrar la distancia son clases distintas |
| Abierto/cerrado | Otra cámara o detector se añade implementando su contrato |
| Sustitución de Liskov | `FakeMonitor` reemplaza a `CameraDistanceMonitor` en las pruebas |
| Segregación de interfaces | El ajuste con regla es `RulerAdjustable`, separado de `DistanceMonitor` |
| Inversión de dependencias | Las pantallas dependen de `DistanceMonitor`, no de la cámara |

## Deuda de diseño

- **`refraction` depende de `acuity`:** lo compartido (`DistanceGuard`, `landolt_c.dart`) podría ir a un módulo común.
- **Lógica en los `State`:** temporizadores y transiciones están en los widgets. Un controlador por prueba permitiría probarlos sin interfaz.
- **`DeviceService` es concreta:** los fakes la heredan; no existe una interfaz.
- **Reglas repartidas:** los límites de calibración están en `Protocol`, pero los umbrales de color en `ColorResult` y los de agudeza en `acuity.dart`.
- **`DistanceCheckBuilder`:** está definido en `core/distance.dart`, pero agudeza y refracción repiten el tipo.
- **Sin Repository:** no hay persistencia. `SessionResult` es el punto natural para introducirlo.
