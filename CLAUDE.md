# eye_manager: contexto para Claude Code

App Flutter (solo Android) de **tamizaje visual orientativo** para estudiantes universitarios. Proyecto universitario (ESPE, Grupo 5: Nicolás García y Rashell Pinos). No es un dispositivo médico: nunca emite diagnóstico, solo "sin hallazgos / repetir / derivar".

Lee en este orden antes de cambiar código:

1. `docs/contexto/01_estado_actual.md`: qué hay hoy en el repositorio y qué está débil.
2. `docs/contexto/02_fundamentos_clinicos.md`: pruebas validadas, umbrales y fuentes.
3. `docs/contexto/03_experiencia_usuario.md`: flujo, pantallas y reglas de UX (prioridad del proyecto).
4. `docs/contexto/04_especificacion_pruebas.md`: algoritmo, parámetros y pruebas unitarias de cada test.
5. `docs/contexto/05_reporte_resultados.md`: reglas de recomendación, confiabilidad, PDF y CSV.
6. `docs/contexto/06_plan_de_tareas.md`: tareas en orden, con criterios de aceptación.
7. `docs/contexto/07_login_api_privacidad.md`: cuenta, términos (LOPDP) y sincronización con la API.

Documentación de fase 2, fuera del repositorio, en `D:\LECTURA\FLUTTER01\documentacion\`:

| Archivo | Contenido |
| --- | --- |
| `hallazgos_2026-12-06.md` | Fallos vistos en el teléfono |
| `investigacion_pruebas_validadas.md` | Fuentes del dial, la duocromática, el color (CCT, HRR, Ishihara) y la LOPDP |
| `plan_fase2.md` | Plan de la fase 2 |
| `api_contrato.md` | Contrato de la API: es la fuente de verdad para la app y el backend |
| `hallazgos_2026-12-07.md`, `plan_fase3.md` | Fase 3: contraste en lugar de dial y duocromática, escalera de color por eje, luz desactivada |
| `investigacion_contraste.md`, `investigacion_tipo_daltonismo_laminas.md` | Fuentes de la prueba de contraste y del análisis del posible tipo de daltonismo |
| `plan_servidor_produccion.md` | Despliegue en Cloudflare Workers + D1 (gratis): pasos manuales, panel, respaldo |
| `pdf_muestra/` | PDF de ejemplo generados por `test/history/report_pdf_samples_test.dart` |

## Subagentes (`.claude/agents/`)

| Agente | Uso |
| --- | --- |
| `dev-color-vision` | Cribado con números, escalera de saturación por eje y perfil de color |
| `dev-contraste` | Prueba de sensibilidad al contraste (C de Landolt) |
| `dev-auth-cliente` | Login, términos y sincronización |
| `dev-backend-api` | Backend: producción en `D:\LECTURA\FLUTTER01\eye_manager_worker` (Workers + D1, TypeScript); `eye_manager_api` (FastAPI) queda como referencia |
| `revisor-clinico` | Fuentes y lenguaje; solo reporta |
| `tester-flutter` | analyze, test, calibración intacta, APK; solo reporta |

Úsalos para trabajo en paralelo (cada uno en su worktree) y pasa siempre el revisor y el tester antes de fusionar.

## Reglas que no se negocian

- **No tocar la calibración.** Única excepción (07/12/2026): la luz (lux) está comentada con la marca `Luz desactivada: evaluación en aula`, porque la evaluación se hace en un aula; no la reactives ni toques nada más sin pedirlo.
  Nada dentro de `lib/features/calibration/**`, `lib/core/device_service.dart`, `lib/core/distance.dart`, `CalibrationResult`, las constantes de distancia, luz y brillo de `Protocol` en `lib/core/models.dart`, ni `test/calibration/**`. Funciona y está probada. Las pruebas nuevas reutilizan `DistanceCheckView` y `DistanceGuard` tal como están.
- Toda la lógica de una prueba va en `features/<prueba>/domain/` como **Dart puro** (sin Flutter), con pruebas unitarias. La UI va en `presentation/`.
- Cada umbral clínico es una constante con nombre y un comentario que cita su fuente (o dice "regla propia del prototipo").
- El texto para el usuario va en español neutro, tuteando, sin lenguaje de diagnóstico ("sospecha", "señal", "conviene revisar").
- No usar solo color para comunicar un estado: siempre icono + texto (los usuarios pueden tener daltonismo).
- No copiar código GPL (FrACT10, QuickCSF) a la app: leer el algoritmo y reimplementarlo.
- Las láminas de color nunca se llaman "Ishihara". El dial y la duocromática se quitaron en fase 3 (solo se leen en sesiones antiguas); el contraste < 1,50 logCS sí deriva.
- Datos de salud = datos sensibles (LOPDP). Sin consentimiento explícito no se envía nada a la API. El token va solo en `flutter_secure_storage`.

## Comandos

```bash
flutter pub get
flutter analyze          # debe quedar en "No issues found!"
flutter test             # todas en verde (1.670 en fase 3)
dart format lib test

# Teléfono de pruebas: Samsung SM A075M, Android 16
flutter run -d R8YL51VSZ5K --dart-define=API_URL=http://<IP-PC>:8000
flutter build apk --release --dart-define=API_URL=https://<api>
flutter install -d R8YL51VSZ5K --release
```

Sin `API_URL`, la app funciona solo en local, sin cuenta (solo para desarrollo y pruebas). Con `API_URL` el **login es obligatorio** (no hay modo demo de cuenta): hace falta internet para entrar; después la evaluación funciona sin red y la cola envía al volver la conexión.

Servidor de producción: `https://eye-manager-api.eye-manage.workers.dev` (ver `documentacion/plan_servidor_produccion.md`).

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
    contrast/     sensibilidad al contraste (C de Landolt, bit-stealing)
    color_vision/ cribado con números + escalera de saturación por eje (HRR) y perfil de color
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

- No compilar ni instalar el APK hasta que el usuario lo pida (usa su teléfono).

## Fechas del proyecto

Hito 3 (resultado, datos, exportación) el jueves 03/12/2026; piloto con estudiantes el 08/12; entrega final (APK) el 10/12.
