# 05. Reporte de resultados

El resultado debe poder defenderse ante el tribunal: cada medida con su valor, intervalo, umbral y fuente, más condiciones, confiabilidad y limitaciones. Implementar en `features/interpretation/domain/interpretation.dart` (Dart puro) y mostrar con `features/result/`.

## Reglas de recomendación

| Medida | Sin hallazgos | Revisar (derivar) | Fuente |
| --- | --- | --- | --- |
| Agudeza de cerca por ojo | LogMAR ≤ 0,30 | > 0,30 (peor que 6/12) | RACGP; categoría OMS |
| Diferencia entre ojos | < 0,20 | ≥ 0,20 | Regla propia |
| Sensibilidad al contraste | ≥ 1,50 logCS | < 1,50 | Orientativo; normas por edad (Beck 1993) |
| Láminas de color | ≥ 17 de 21 | ≤ 13 (14 a 16: repetir) | Regla propia, no validada |
| D-15 | C-index ≤ 1,78 | > 1,78, con tipo por ángulo | Vingrys y King-Smith 1988 |
| Amsler | Sin anomalías | Cualquier anomalía | Boon et al. 2024 |
| CVS-Q | < 6 | ≥ 6 → consejos de higiene visual, **no deriva** | Seguí et al. 2015 |
| Dial y duocromática | | Nunca cambian la recomendación | Sin validación en pantalla |

**Prioridad**: no válida (calibración) → derivar → repetir → sin hallazgos. Una sesión con confiabilidad baja muestra "Repetir" como acción principal; si además hay un motivo de derivación, se muestra también ("Repite la evaluación; si se confirma, conviene revisar...") para no ocultarlo.

Agudeza entre 0,12 y 0,30: "sin hallazgos" según RACGP, pero el reporte la muestra con su categoría y una nota si además el CVS-Q es positivo o hay señal orientativa consistente. Si prefieren un tramo "límite" que pida repetir, es una **regla propia** y debe decirlo.

## Confiabilidad

| Fuente | Puntos |
| --- | --- |
| Optotipo de control fallado (agudeza o contraste) | +2 cada uno |
| Rostro perdido durante una prueba (`faceLost`) | +1 por ojo |
| Pausas por distancia | +1 desde 1, +1 más desde 3, por ojo |
| Láminas sin respuesta a tiempo | +1 desde 3, +1 más desde 6 |
| Dial o duocromática inconsistentes (0 o 1 coincidencia) | +1 |
| Respuestas en menos de 300 ms (más del 20 % de los ensayos) | +1 |

Alta 0–1, media 2–3, baja ≥ 4. Además, **más de 1 control fallado = baja** directamente. La calibración no válida sigue invalidando la sesión como hoy.

## Pantalla de resultado

Ver orden y textos en `docs/contexto/03_experiencia_usuario.md`. Cada motivo de la recomendación aparece como viñeta con el valor y el umbral ("Ojo izquierdo: LogMAR 0,42 (IC 0,34–0,50), peor que 0,30").

## Guardado

Al llegar al resultado la sesión se guarda en SQLite (`SqliteSessionRepository`, ya en el parche). El historial permite abrir, borrar y exportar.

## PDF (una página A4)

Encabezado (código anónimo, fecha), recomendación con motivos, confiabilidad, tabla por ojo (agudeza con IC y Snellen, categoría OMS, contraste, Amsler, datos orientativos), color (láminas, D-15 con tipo y C-index), CVS-Q, condiciones, limitaciones y aviso "no es un diagnóstico". Las fuentes estándar del paquete `pdf` solo cubren Latin-1: el parche ya reemplaza guiones largos y símbolos.

## CSV (una fila por sesión, para el piloto)

UTF-8 con BOM, separador coma, decimales con punto (lo leen Excel, R y Python). Columnas del parche más las nuevas:

- `od_logmar`, `od_ic_bajo`, `od_ic_alto`, `od_controles_fallados`, ídem `oi_*`
- `od_logcs`, `oi_logcs`, `od_amsler_anormal`, `oi_amsler_anormal`, `od_amsler_pct`, `oi_amsler_pct`
- `d15_c_index`, `d15_s_index`, `d15_angulo`, `d15_tipo`
- `cvsq_puntaje`, `cvsq_positivo`, `edad_rango`, `usa_lentes`, `lentes_puestos`
- `od_dial_eje`, `od_dial_consistencia`, `od_duo`, `od_duo_consistencia`, ídem `oi_*`
- Columnas vacías para el examen de referencia: `clinico_od_esfera`, `clinico_od_cilindro`, `clinico_od_eje`, `clinico_od_agudeza_logmar`, ídem `oi`, `clinico_ishihara_impreso_aciertos`, `clinico_d15_fisico`, `observaciones`

Con esas columnas el informe final puede calcular sensibilidad, especificidad y acuerdo (Bland-Altman para LogMAR) contra el examen optométrico del piloto.

## Limitaciones que el reporte debe listar

- Agudeza de cerca a 40 cm: no detecta bien miopía leve ni hipermetropía; desde los 40 años se confunde con presbicia.
- Landolt C puede sobrestimar la agudeza frente a letras; la resolución de pantalla limita la medida por debajo de LogMAR 0,0 a 0,2 según el teléfono.
- Contraste sin fotómetro, con curva sRGB supuesta y rango limitado por 8 bits.
- Láminas propias no validadas; D-15 validado en un solo modelo de teléfono.
- Amsler de baja sensibilidad.
- Dial y duocromática sin validación en pantalla, solo orientativos.
- Diferencia entre ojos de 0,2 como motivo de derivación es regla propia.

## Fase 3 (07/12/2026): reporte

- **Recomendación**: contraste < 1,50 en algún ojo → derivar; perfil de color protán, deután, rojo-verde, tritán o mixto → derivar; perfil poco confiable → repetir. La luz ya no invalida.
- **PDF** (`lib/features/history/data/report_pdf.dart`, `report_pdf_color.dart`): página 1 para el estudiante (recomendación, agudeza y contraste, color en lenguaje simple, CVS-Q, condiciones, advertencias y limitaciones); página 2 para el investigador (posible tipo, grado y confianza; barras del índice por eje; escalera por nivel; cómo se decidió; calidad; detalle de contraste; fuentes). Muestras en `documentacion/pdf_muestra/`.
- **CSV**: `od/oi_contraste_logcs`, `_contraste_estado`, `_contraste_en_techo`, `_contraste_pausas`; `color_perfil_tipo`, `color_grado`, `color_confianza`, `iee_protan/deutan/tritan`, `umbral_protan/deutan/tritan`, `color_validez`.
- **Envío**: la app añade `color.profile` al payload (ver `documentacion/api_contrato.md`).
