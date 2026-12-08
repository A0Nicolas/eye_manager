# 06. Plan de tareas para Claude Code

Orden pensado para las fechas del proyecto (Hito 3: 03/12, piloto: 08/12, entrega: 10/12). Cada tarea es un commit o PR pequeño. Al terminar cada una: `flutter analyze` sin avisos, `flutter test` en verde y `git diff --stat` sin cambios en archivos de calibración.

| Tarea | Para | Prioridad |
| --- | --- | --- |
| T0 Aplicar parche y alinear reglas | Hito 3 | Alta |
| T1 Modelo v2 y migración | Piloto | Alta |
| T2 Motor de agudeza letra a letra | Piloto | Alta |
| T3 UI de agudeza (8 direcciones, práctica, controles) | Piloto | Alta |
| T4 Preguntas previas y CVS-Q | Piloto | Alta |
| T5 Dial y duocromática repetidos y orientativos | Piloto | Media |
| T6 Reporte v2 (pantalla, PDF, CSV, confiabilidad) | Piloto | Alta |
| T7 Sensibilidad al contraste | Entrega | Media |
| T8 D-15 | Entrega | Media |
| T9 Amsler | Entrega | Baja |
| T10 Pulido de UX y accesibilidad | Entrega | Alta |

## T0. Aplicar parche y alinear reglas

Aplicar `parche/0001-*.patch` de la carpeta de contexto (fuera del repo). Luego, según `docs/contexto/05`:
- Derivar por agudeza solo con > 0,3 (ya está: `reducedMinTenths = 4`).
- Quitar que "límite + signo de dial o duocromática" derive; dial y duocromática no cambian la recomendación.
- Decidir con Nicolás si el tramo 0,2–0,3 se muestra como "sin hallazgos" con nota (recomendado, RACGP) o "repetir" (regla propia).
- Ajustar `test/interpretation/interpretation_test.dart` (la matriz ya separa normal, límite y reducida).

**Aceptación**: pruebas en verde; una sesión con LogMAR 0,3 y dial marcado no deriva.

## T1. Modelo v2 y migración

`docs/contexto/04` sección G. Codec `v: 2` que lee v1. **Aceptación**: prueba que guarda una sesión v1 en SQLite, la lee con el código nuevo y conserva la agudeza (×10).

## T2. Motor de agudeza

`docs/contexto/04` sección A, en `features/acuity/domain/`. Todas las pruebas unitarias listadas ahí. **Aceptación**: el ejemplo a mano da 0,30; el respondedor al azar no aprueba; el ideal converge.

## T3. UI de agudeza

Teclado 3 × 3 de 8 direcciones + "No la distingo", práctica, controles, contador "Optotipo n de ~20", `Semantics` en cada botón. Reutilizar `DistanceGuard`. Pruebas de widget en 320 × 568 y 384 × 853 con escala 1,0 y 1,5, sin desbordes (copiar el patrón de `test/acuity/acuity_screen_test.dart`).

## T4. Preguntas previas y CVS-Q

Primero verificar ítems y puntuación en el artículo (ver `docs/contexto/04` F). Etapa nueva antes de la calibración en `SessionFlow` (sin tocar `CalibrationScreen`). Una pregunta por pantalla, avance automático, "Atrás".

## T5. Dial y duocromática

`docs/contexto/04` sección D. Mover sus datos en el resultado a "Datos orientativos".

## T6. Reporte v2

`docs/contexto/05` completo: reglas, confiabilidad con controles, pantalla con "¿Qué significa?" y "Repetir solo esta prueba", PDF y CSV con columnas nuevas. **Aceptación**: prueba que el CSV tiene una columna por cada nombre de `docs/contexto/05` y filas del mismo largo; PDF se genera para sesión vacía, normal y completa.

## T7. Contraste

`docs/contexto/04` sección B. **Aceptación**: tabla de valores de 8 bits por nivel en una prueba; respondedor ideal con umbral 1,2 da 1,20.

## T8. D-15

`docs/contexto/04` sección E2. Generar `d15_caps.dart` con script en `tool/`. **Aceptación**: orden perfecto C-index 1,00; tres casos contra el paquete R `CVD` dentro de tolerancia.

## T9. Amsler

`docs/contexto/04` sección C.

## T10. UX y accesibilidad

Recorrer `docs/contexto/03` como lista de verificación: tiempos por etapa (medirlos en el teléfono), textos, TalkBack, escala de texto, estados con icono + texto, agrupación por ojo con un solo cambio de ojo tapado.

## Protocolo sugerido para el piloto (08/12)

- Cada estudiante hace la app y, el mismo día, el examen de referencia (optómetra o cartilla impresa + Ishihara impreso + D-15 físico si lo hay).
- Exportar el CSV y llenar las columnas `clinico_*`.
- Medidas para el informe: sensibilidad y especificidad de "derivar" frente al examen; Bland-Altman de LogMAR app vs. clínico; concordancia de color (kappa).
- Pedir a 5 estudiantes que repitan la app el mismo día para estimar la variabilidad test-retest.

---

# Fase 2 (desde el 06/12/2026)

Plan completo: `D:\LECTURA\FLUTTER01\documentacion\plan_fase2.md`. Hallazgos: `documentacion/hallazgos_2026-12-06.md`. Rama: `fase2-pruebas-login`. Los agentes de `.claude/agents/` trabajan cada uno en su worktree.

| Tarea | Agente | Estado |
| --- | --- | --- |
| T11 Dial con tríos de líneas y tamaño por dpi; duocromática con anillos de 6/12, experimental | dev-refraccion | Hecho |
| T12 `DistanceGuard` en modo monocular: sin pausas falsas con el ojo tapado | dev-refraccion | Hecho |
| T13 Corregir el logo superpuesto (`BrandMark`) | dev-refraccion | Hecho |
| T14 Catálogo de láminas (transformación, desaparición, dígito oculto, tritán, clasificación) más CCT adaptativo de 3 ejes, con tipo y severidad | dev-color-vision | Hecho |
| T15 Login, registro, términos (LOPDP) y sincronización con la API | dev-auth-cliente | Hecho |
| T16 Backend FastAPI + PostgreSQL (`eye_manager_api`) | dev-backend-api | Hecho (70 pruebas; PostgreSQL y Docker sin probar) |
| T17 Integración: codec v5, resultado, PDF y CSV; revisor clínico y tester; APK en el teléfono R8YL51VSZ5K | principal | Hecho: v5, revisión clínica aplicada, APK instalado el 07/12 |

**Aceptación de la fase 2**:
- `flutter analyze` y `flutter test` en verde.
- `pytest` del backend en verde.
- Registro → sesión → fila en `/admin/sessions.csv`.
- En el teléfono: el dial y la duocromática se distinguen, no hay pausas falsas con el ojo tapado y el logo no se superpone.

D-15 (T8), contraste (T7) y Amsler (T9) siguen pendientes.

## Estado al 07/12/2026

- **Integración**: `flutter test` con 1.617 pruebas en verde, `flutter analyze` limpio y calibración sin cambios. Formato de sesión v5.
- **Revisión clínica** (`revisor-clinico`), cambios aplicados:
  - la lámina se muestra 3 s y luego hay 4 s para escribir (regla propia);
  - tolerancia del ojo tapado al ±15 % (antes ±25 %);
  - limitaciones visibles del CCT y de la distancia con el ojo tapado;
  - tritán ≥ 150 fuera de lo normal;
  - sin CCT, fallar las láminas tritán da "repetir".
- **Pendientes menores de la revisión**:
  - el PDF muestra el tipo y el grado de color aunque la sesión no sea válida (alinearlo con `showsClassification`);
  - el CSV no incluye los umbrales del CCT.
- **Pendientes de la prueba de color**:
  - el CCT en 320×568 no registra si la C quedó más chica que 4,3°;
  - la C no tiene límite de tiempo.
- **Riesgos para el piloto**: las láminas de dígito oculto y de transformación son aproximaciones. Hay que vigilar si una persona con visión normal ve la cifra B.
- **Backend**: corre en la PC de desarrollo (`http://192.168.100.4:8000`, SQLite). Para el piloto hay que desplegarlo con HTTPS (Render + Neon) o mantener la PC encendida en la misma red WiFi.

## Fase 3 (07/12/2026)

| Tarea | Estado |
| --- | --- |
| T18 Luz comentada en calibración (evaluación en aula) | Hecho |
| T19 Modelo v6: `ContrastResult`, `PlateRecord`, `SessionStage.contrast` | Hecho |
| T20 Prueba de contraste (dominio, pantalla, flujo) | Hecho |
| T21 Escalera de color por eje y perfil del posible tipo | Hecho |
| T22 Reglas de recomendación con contraste y perfil | Hecho |
| T23 PDF de 2 páginas, pantalla de resultado, CSV | Hecho |
| T24 Backend: columnas de contraste y perfil (migración 0002) | Hecho |
| T25 Revisión clínica y de pruebas; APK cuando el usuario lo pida | En curso |
