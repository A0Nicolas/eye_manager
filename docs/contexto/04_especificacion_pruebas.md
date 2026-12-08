# 04. Especificación de las pruebas

Cada prueba se programa como **motor en Dart puro** (`features/<prueba>/domain/`), inmutable o con estado explícito, con semilla de `Random` inyectable para pruebas, y una pantalla en `presentation/`. El motor no sabe nada de widgets; la pantalla solo dibuja el estímulo que el motor pide y le pasa la respuesta.

Convención de unidades nueva: **LogMAR en centésimas enteras** (`logMarCenti`, 2 = 0,02). Los umbrales pasan a: normal ≤ 10, derivar > 30, diferencia entre ojos ≥ 20.

Cada ensayo se guarda como registro (`Trial`) con: nivel, estímulo, respuesta, acierto, tiempo de respuesta en ms, si fue de práctica o de control, y si hubo pausa por distancia justo antes. Esto permite recalcular la puntuación y auditar la prueba.

---

## A. Agudeza visual (reemplaza `features/acuity/domain/acuity.dart`)

**Optotipo**: Landolt C (ISO 8596), diámetro exterior = 5 × abertura; abertura = 10^LogMAR minutos de arco a 40 cm. Reutilizar `optotypeDiameterPx` (pasarla a centésimas) y el `RenderBox` de `landolt_c.dart`.

**Orientaciones**: 8 (cada 45°). Si la abertura mide menos de 3 px físicos en ese nivel, usar solo 4 (las diagonales se dibujan mal); guardar `choices` (4 u 8) en cada ensayo.

**Algoritmo (puntuación letra a letra, estilo ETDRS):**

1. **Práctica**: 2 optotipos a LogMAR 1,0, sin puntuar. Si falla ambos, repetir la explicación una vez; si vuelve a fallar ambos, el resultado es "peor que 1,0" y se pasa al otro ojo.
2. **Localización**: 1 optotipo por nivel, empezando en 0,5 y bajando de 0,2 en 0,2 (0,5 → 0,3 → 0,1) mientras acierte. Si falla en 0,5, subir a 0,7 y 0,9. `P` = último nivel acertado (1,0 si ninguno).
3. **Líneas completas**: empezar en `S = min(1,0; P + 0,1)`. Mostrar 5 optotipos por línea, orientaciones sin repetir más de 2 seguidas (`OrientationSequence` ya lo hace).
   - Si la **primera** línea tiene menos de 4 aciertos, subir una línea (S += 0,1) y repetir, hasta que una tenga 4 o más o se llegue a 1,0.
   - Bajar línea a línea hasta una línea con **4 o más fallos** o hasta terminar la línea 0,0 (límite de pantalla).
4. **Controles**: 2 optotipos de control a LogMAR 1,0 insertados en posiciones al azar durante el paso 3. No puntúan. Cada fallo suma a la confiabilidad (ver `docs/contexto/05`).
5. **Puntuación**: `LogMAR = S + 0,1 − 0,02 × N`, con N = aciertos en todas las líneas completas mostradas (las líneas por encima de S se acreditan implícitamente). Si se completó 0,0 con 5 aciertos, informar "≤ 0,00 (límite de pantalla)".
6. **Intervalo**: bootstrap de 1.000 réplicas remuestreando con reemplazo los 5 resultados de cada línea y recalculando el puntaje; IC 95 % = percentiles 2,5 y 97,5. Semilla fija en pruebas.

**Salida** (`AcuityResult` v2): `logMarCenti`, `ciLowCenti`, `ciHighCenti`, `trials`, `catchFailed`, `faceLost`, `distancePauses`, `screenLimited` (bool), `durationMs`.

**Pruebas unitarias mínimas:**
- Todos aciertos desde S = 0,5 → 0,00 y `screenLimited`.
- Ejemplo a mano: S = 0,4; líneas 0,4 (5/5), 0,3 (4/5), 0,2 (1/5) → N = 10 → 0,5 − 0,20 = **0,30**.
- Primera línea con 3/5 sube una línea.
- Termina con 4 fallos en una línea.
- Respondedor al azar simulado (p = 1/8) con semilla: la media de 500 corridas queda peor que 0,7.
- Respondedor ideal con umbral 0,32 (acierta si nivel ≥ umbral, azar si no): la media queda en 0,32 ± 0,06.
- Los controles no cambian N.
- IC: ancho > 0 salvo cuando todas las líneas son 5/5 o 0/5.

**Alternativa opcional (fase 3)**: escalera adaptativa Best PEST o QUEST (18 a 24 ensayos, bonus cada 6.º desde el 12 a 1,6 × umbral, umbral al 56,25 %, +0,05 LogMAR DIN/ISO), portando QuestHandler de PsychoJS. Solo si sobra tiempo; la letra a letra ya es una puntuación validada.

---

## B. Sensibilidad al contraste (nuevo, `features/contrast/`)

**Estímulo**: Landolt C de tamaño fijo, diámetro exterior 2,8° a 40 cm (≈ 19,6 mm), 8 orientaciones, centrado, fondo blanco.

**Niveles**: logCS 0,00 a 1,65 en pasos de 0,15 (12 niveles). Contraste de Weber C = 10^(−logCS); luminancia del optotipo = (1 − C) × luminancia del fondo.

**Dibujo**: convertir la luminancia relativa a valor de 8 bits con la curva sRGB (`color_math.dart` ya tiene `_encode` / `_decode`). Guardar el **contraste realmente conseguido** tras cuantizar. Si dos niveles caen en el mismo valor de 8 bits, el rango termina en el último nivel distinto y se informa como "≥ X". No hay fotómetro: declararlo como limitación.

**Algoritmo (tripletes Pelli-Robson):**
1. Práctica: 2 ensayos a logCS 0,00.
2. Empezar en 0,30. Tripletes de 3 ensayos por nivel; pasa con 2 de 3. Si falla el primer triplete, volver a 0,00 y subir desde ahí.
3. Subir 0,15 mientras pase; terminar en el primer triplete fallado o al llegar al máximo representable.
4. Puntaje = logCS del último triplete aprobado. 1 control a logCS 0,00 insertado al azar.

**Salida**: `logCs`, `maxRepresentableLogCs`, `trials`, `catchFailed`.

**Pruebas**: cuantización sRGB (valores de 8 bits por nivel, monotonía), regla 2 de 3, final en primer fallo, respondedor ideal con umbral 1,2 → 1,20.

---

## C. Rejilla de Amsler (nuevo, `features/amsler/`, opcional)

- Celda de 1° a 40 cm = 6,98 mm → `px = 6,98 × dpi / 25,4`. Rejilla de N × N con N = el mayor par ≤ 10 que entre en el lado corto (mínimo 8). Punto de fijación central.
- Por ojo, con el otro tapado. Tres preguntas Sí/No antes (punto central, 4 esquinas, líneas onduladas o borrosas) y luego marcado de celdas.
- **Salida**: `centerSeen`, `cornersSeen`, `distortionReported`, `markedCells` (lista de (fila, columna)), `percentMarked`, `quadrants`.
- **Anormal** si no ve el punto central, no ve las esquinas o marca alguna celda.
- Pruebas: cálculo de N por dpi y tamaño, cuadrantes, regla de anormalidad.

---

## D. Dial astigmático y duocromática (ajuste de `features/refraction/`)

**Orientativos: nunca cambian la recomendación.**

- **Dial**: 3 presentaciones con el dial rotado 0°, 10° y 20° en orden aleatorio. El usuario toca la línea más oscura o "Todas iguales". Se convierte el radio tocado a eje real (0° a 180°). **Señal de astigmatismo con eje** solo si 2 de 3 coinciden en ±15°.
- **Duocromática**: 4 presentaciones, alternando qué lado es rojo. Señal solo si 3 de 4 respuestas son el mismo color.
- **Salida**: `axisDeg?`, `dialConsistency` (0 a 3), `duochrome?`, `duoConsistency` (0 a 4), respuestas crudas.

---

## E. Visión del color

### E1. Láminas (se conservan, `features/color_vision/`)

- No llamarlas "Ishihara" en la UI ni en el informe: "láminas pseudoisocromáticas generadas".
- Mantener 21 puntuables y el corte 17/13, documentado como **regla propia no validada**.
- Las 4 láminas de clasificación protán/deután se reemplazan por el D-15.

### E2. Farnsworth D-15 (nuevo, `features/color_vision/domain/d15.dart`)

- **Datos**: ficha piloto + 15 fichas. Generar offline `d15_caps.dart` desde el conjunto `FarnsworthD15` del paquete R `CVD` (o de su fuente citada): coordenadas CIELUV para puntuar y sRGB (D65) para dibujar. Guardar el script de generación en `tool/` y citar el origen en el archivo generado. **No escribir las coordenadas de memoria.**
- **UI**: fichas circulares de ≥ 1,5° (≈ 10 mm) sobre gris neutro; la piloto fija a la izquierda; las 15 mezcladas al azar abajo; el usuario toca en orden (ver `docs/contexto/03`). Ambos ojos, sin límite de tiempo.
- **Puntuación (Vingrys y King-Smith 1988)**: vectores de diferencia (Δu*, Δv*) entre fichas consecutivas en el orden del usuario, incluyendo la piloto; momentos de inercia → **ángulo de confusión**, radio mayor y menor; **C-index** = radio mayor / radio mayor del orden perfecto; **S-index** = radio mayor / radio menor; TES.
- **Clasificación**: C-index ≤ 1,78 normal. Si > 1,78: ángulo +3° a +17° protán, −4° a −11° deután, < −70° tritán; fuera de esos rangos, "no determinado".
- **Pruebas**: orden perfecto → C-index = 1,00; casos de prueba generados con `CVD::Color.Vision.VingrysAndKingSmith` para un orden protán, uno deután y uno tritán típicos (tolerancia 0,01 en índices y 0,5° en ángulo).

---

## F. Cuestionario CVS-Q (nuevo, `features/questionnaire/`)

- 16 síntomas. Por cada uno: frecuencia (Nunca / Ocasionalmente / A menudo o siempre) y, si no es "Nunca", intensidad (Moderada / Intensa). Puntaje por ítem a partir de frecuencia × intensidad recodificada; suma total; **≥ 6 = síndrome visual informático**.
- **Antes de programar**: confirmar con [Seguí et al. 2015](https://core.ac.uk/download/32323035.pdf) el texto exacto de los 16 ítems, la recodificación de frecuencia × intensidad, el rango total y la licencia de uso. Borrador de ítems a verificar: ardor, picor, sensación de cuerpo extraño, lagrimeo, parpadeo excesivo, enrojecimiento ocular, dolor ocular, pesadez de párpados, sequedad ocular, visión borrosa, visión doble, dificultad al enfocar de cerca, sensibilidad a la luz, halos de colores alrededor de los objetos, sensación de ver peor, dolor de cabeza.
- Preguntas previas en la misma etapa (no son del CVS-Q): rango de edad (18–24, 25–39, 40 o más), "¿usas lentes o lentes de contacto?" y "¿los llevas puestos ahora?".
- **Salida**: `answers` (16), `score`, `positive`, `ageRange`, `wearsCorrection`, `correctionOn`.

---

## G. Modelo de datos v2

`SessionResult` gana: `questionnaire`, `contrast[Eye]`, `amsler[Eye]`, `d15`, y `AcuityResult`/`RefractionResult` v2. El codec JSON pasa a `v: 2` y **debe leer sesiones v1** del parche de fase 1 (convertir `logMarTenths` a centésimas × 10). Prueba de migración obligatoria.

`SessionResult.complete` se redefine por etapas obligatorias (CVS-Q, agudeza, contraste, láminas, D-15); Amsler, dial y duocromática son opcionales.

## Fase 3 (07/12/2026): especificación vigente

- **Contraste** (`lib/features/contrast/domain/contrast.dart`): práctica a logCS 0,00; inicio en 0,60; 4 C por nivel, aprueba con 3 de 4 (azar 5,1 %); 2 fallos terminan el nivel; la puntuación es el último nivel aprobado; si se aprueba el techo, «≥ techo». Fallar la práctica 2 veces deja la puntuación nula → «repetir».
- **Color** (`lib/features/color_vision/domain/plates.dart`, `color_profile.dart`): 1 demostración + 3 de desaparición + 2 de transformación; escalera rojo-verde L1–L5 (Δu′v′ 0,020/0,030/0,045/0,065/0,082) con figura protán y deután por lámina; escalera tritán T1–T4 (0,025/0,040/0,060/0,085) con control acromático; 2 láminas en blanco. El estudiante toca los cuadrantes con figura.
- **Perfil**: índice de error por eje (peso w_k = k), umbral por eje, discordancias n_PD/n_DP, tipo (protán, deután, rojo-verde sin tipo, tritán, mixto), grado (leve/moderado/fuerte, estructura HRR), confianza y validez. Constantes en `ColorProfileRules`, regla propia del prototipo salvo donde se cita.
- Las pruebas usan observadores simulados (Viénot/Brettel y Machado 2009): `test/color_vision/support/observers.dart`.
