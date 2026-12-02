# eye_manager: contexto para Claude Code

App Flutter (solo Android) de **tamizaje visual orientativo** para estudiantes universitarios. Proyecto universitario (ESPE, Grupo 5: Nicolás García y Rashell Pinos). No es un dispositivo médico: nunca emite diagnóstico, solo "sin hallazgos / repetir / derivar".

Lee en este orden antes de cambiar código:

1. `docs/contexto/01_estado_actual.md`: qué hay hoy en el repositorio y qué está débil.
2. `docs/contexto/02_fundamentos_clinicos.md`: pruebas validadas, umbrales y fuentes.
3. `docs/contexto/03_experiencia_usuario.md`: flujo, pantallas y reglas de UX (prioridad del proyecto).
4. `docs/contexto/04_especificacion_pruebas.md`: algoritmo, parámetros y pruebas unitarias de cada test.
5. `docs/contexto/05_reporte_resultados.md`: reglas de recomendación, confiabilidad, PDF y CSV.
6. `docs/contexto/06_plan_de_tareas.md`: tareas en orden, con criterios de aceptación.

## Reglas que no se negocian

- **No tocar la calibración.** Nada dentro de `lib/features/calibration/**`, `lib/core/device_service.dart`, `lib/core/distance.dart`, `CalibrationResult`, las constantes de distancia, luz y brillo de `Protocol` en `lib/core/models.dart`, ni `test/calibration/**`. Funciona y está probada. Las pruebas nuevas reutilizan `DistanceCheckView` y `DistanceGuard` tal como están.
- Toda la lógica de una prueba va en `features/<prueba>/domain/` como **Dart puro** (sin Flutter), con pruebas unitarias. La UI va en `presentation/`.
- Cada umbral clínico es una constante con nombre y un comentario que cita su fuente (o dice "regla propia del prototipo").
- El texto para el usuario va en español neutro, tuteando, sin lenguaje de diagnóstico ("sospecha", "señal", "conviene revisar").
- No usar solo color para comunicar un estado: siempre icono + texto (los usuarios pueden tener daltonismo).
- No copiar código GPL (FrACT10, QuickCSF) a la app: leer el algoritmo y reimplementarlo.

## Comandos

```bash
flutter pub get
flutter analyze          # debe quedar en "No issues found!"
flutter test             # todas en verde (1.112 tras aplicar el parche de fase 1)
dart format lib test
```

Si una prueba falla, vuelve a correr solo ese archivo (`flutter test test/<ruta>`) mientras lo corriges.

## Arquitectura

```
lib/
  app/            app.dart (MaterialApp, rutas), session_flow.dart (etapas de la evaluación)
  core/           models.dart (SessionResult y resultados), device_service.dart, distance.dart
  design/         tokens, tema, botones, tarjetas, escalas, ilustraciones (reutilizar siempre)
  features/
    calibration/  NO TOCAR
    acuity/       Landolt C y escalera de agudeza
    refraction/   dial astigmático y duocromática
    color_vision/ láminas pseudoisocromáticas generadas (simulación Viénot 1999)
    interpretation/ reglas de recomendación (Dart puro)
    result/       pantalla de resultado y textos compartidos (domain/report_text.dart)
    history/      (parche fase 1) SQLite, CSV, PDF, pantalla de historial
    home/         inicio
```

Convenciones del código existente:

- Agudezas en **décimas de LogMAR enteras** (`logMarTenths`, 1 = 0,1) para no comparar flotantes. La especificación nueva pasa a **centésimas** (`logMarCenti`, pasos de 0,02); ver `docs/contexto/04`.
- Comentarios y nombres de pruebas en español. Estilo de pruebas: matrices de casos escritas a mano, `testWidgets` con varios tamaños de pantalla y escala de texto ×1,5 para detectar desbordes.
- `SessionFlow` solo avanza (`_go` ignora etapas anteriores) y es dueño de la cámara.

## Estado del parche de fase 1

Aplicado en la rama `fase1-datos-reporte` sobre `4058d82` (el parche original está en la carpeta `eye_manager_contexto/parche/`, fuera del repo). Añade historial SQLite, exportación CSV y PDF, índice de confiabilidad, diferencia entre ojos y nuevos umbrales. El ajuste para alinearlo con la investigación es la tarea T0 en `docs/contexto/06_plan_de_tareas.md`.

## Fechas del proyecto

Hito 3 (resultado, datos, exportación) el jueves 03/12/2026; piloto con estudiantes el 08/12; entrega final (APK) el 10/12.
