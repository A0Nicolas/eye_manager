# 03. Experiencia de usuario

La prioridad del proyecto es que un estudiante sin ayuda termine la evaluación en **unos 12 minutos**, entienda cada paso y salga con un resultado que sepa leer. Todo lo de esta sección se apoya en los componentes de `lib/design/` (`FlowScaffold`, `FlowStep`, `AppCard`, `ResultCard`, `NoticeBanner`, `PrimaryButton`, `SecondaryButton`, `ConditionTile`, ilustraciones). No crear estilos nuevos si existe uno.

## Flujo propuesto

| # | Etapa | Ojo | Tiempo objetivo | Cámara | Nuevo |
| --- | --- | --- | --- | --- | --- |
| 1 | Inicio + consentimiento breve | | 20 s | No | Texto de consentimiento |
| 2 | Preguntas previas: rango de edad, ¿usas lentes y los llevas puestos?, CVS-Q (16 ítems) | | 2 min | No | Sí |
| 3 | Calibración (sin cambios) | | 40 s | Sí | |
| 4 | Agudeza (práctica + prueba) | OD, luego OI | 2 × 70 s | Sí | Motor nuevo |
| 5 | Sensibilidad al contraste | OD, luego OI | 2 × 45 s | Sí | Sí |
| 6 | Rejilla de Amsler | OD, luego OI | 2 × 30 s | Sí | Sí (opcional) |
| 7 | Dial y duocromática (orientativos) | OD, luego OI | 2 × 30 s | Sí | Repetidos |
| 8 | Control de distancia y luz | Ambos | 10 s | Sí | |
| 9 | Láminas de color | Ambos | 90 s | No | |
| 10 | D-15 | Ambos | 90 s | No | Sí |
| 11 | Resultado + guardar + compartir | | | No | Reporte nuevo |

Agrupar por ojo (OD: agudeza → contraste → Amsler → dial; luego OI) evita pedir 4 veces que se tape un ojo. Solo hay un cambio de ojo tapado en toda la evaluación. Implementarlo como etapas nuevas en `SessionFlow` sin tocar `CalibrationScreen`.

## Principios

1. **Una instrucción por pantalla**, con ilustración y verbo al inicio ("Tápate el ojo izquierdo con la palma").
2. **Práctica antes de puntuar.** Cada prueba empieza con 2 ensayos grandes sin puntuar. Si falla los 2, se repite la explicación una vez.
3. **Sin retroalimentación de acierto** durante la prueba (estándar clínico), pero sí confirmación neutra de que la respuesta se registró: vibración corta (`HapticFeedback.selectionClick`) y el optotipo desaparece.
4. **Siempre se puede decir "No la distingo".** Es un botón de igual tamaño, nunca escondido. Cuenta como fallo.
5. **Progreso visible**: barra de etapas (`FlowStep`) y "Optotipo 7 de ~20" o "Paso 2 de 4". Mostrar tiempo restante estimado en las pantallas de introducción.
6. **Pausa sin penalizar**: si la distancia sale del rango, `DistanceGuard` ya pausa; al volver, la prueba sigue donde estaba. Un botón "Pausa" visible en cada prueba.
7. **Repetir solo lo que falló**: desde el resultado, "Repetir solo esta prueba" en cada tarjeta, en lugar de rehacer los 12 minutos.
8. **Lenguaje no diagnóstico**: "señal", "conviene revisar", "sin hallazgos en este tamizaje". Nunca "tienes miopía".

## Entrada de respuestas

| Prueba | Control | Detalle |
| --- | --- | --- |
| Agudeza (Landolt 8) | Teclado 3 × 3: 8 flechas alrededor y "No la distingo" en el centro | Botones ≥ 56 dp, separados ≥ 8 dp. Alternativa: deslizar en 8 direcciones sobre toda la pantalla, con el teclado siempre disponible |
| Contraste | Mismo teclado (con 4 direcciones si se usa E) | El optotipo grande queda arriba, el teclado abajo |
| Amsler | Tocar o arrastrar sobre la rejilla para marcar celdas; "Deshacer" y "No veo nada raro" | Antes, 3 preguntas Sí/No: ¿ves el punto central?, ¿ves las 4 esquinas?, ¿alguna línea ondulada o borrosa? |
| Dial | Tocar la línea más oscura o "Todas iguales" | Zonas táctiles amplias en cada radio |
| Duocromática | 3 botones: Rojo / Verde / Iguales | El orden de lados cambia entre presentaciones |
| Láminas de color | Teclado numérico + "No veo número" (ya existe) | |
| D-15 | **Tocar en secuencia**: la ficha más parecida a la última colocada; "Deshacer" | Tocar es más fácil que arrastrar en móvil. Las fichas colocadas aparecen en una fila arriba |
| CVS-Q | Por ítem: ¿con qué frecuencia? (3 opciones) y, si aplica, ¿intensidad? (2 opciones) | Una pregunta por pantalla con avance automático y botón "Atrás" |

## Pantalla de resultado

Orden de arriba hacia abajo:

1. **Tarjeta principal**: recomendación con icono + texto (Sin hallazgos / Repetir / Conviene revisar), una frase de qué hacer, y los motivos en viñetas ("Ojo izquierdo: agudeza de cerca LogMAR 0,42, peor que 0,30").
2. **Confiabilidad** (alta / media / baja) con su motivo en una línea.
3. **Por ojo**: agudeza (LogMAR con intervalo, Snellen, categoría OMS), contraste, Amsler; dial y duocromática bajo un subtítulo "Datos orientativos".
4. **Color**: láminas y D-15 (tipo y severidad).
5. **Síntomas por pantallas** (CVS-Q) con consejos 20-20-20 si ≥ 6.
6. **Condiciones** de la prueba (ya existe) y **Limitaciones** plegadas en un "¿Qué no mide esta app?".
7. Acciones: "Compartir reporte PDF", "Repetir solo esta prueba" en cada tarjeta, "Nueva evaluación".

Cada tarjeta tiene un "¿Qué significa?" plegable con 2 a 3 frases en lenguaje llano.

## Accesibilidad

- Probar cada pantalla nueva con escala de texto ×1,0 y ×1,5 y en 320 × 568 (como las pruebas actuales).
- `Semantics` en cada control; TalkBack debe leer "Abertura hacia arriba a la derecha", no "botón".
- Contraste de UI ≥ 4,5:1 (excepto los estímulos de prueba).
- Estados con icono + texto, nunca solo color.
- Sin límites de tiempo, excepto las láminas (3 s, como el protocolo de láminas). Avisar antes de esa prueba que hay límite.

## Textos clave (borrador)

- Antes de agudeza: "Tápate el ojo izquierdo con la palma, sin apretar. Mira el anillo y toca hacia dónde está abierto. Si no lo distingues, toca «No la distingo»: es normal que los últimos sean difíciles."
- Antes de contraste: "Ahora el anillo será grande pero cada vez más pálido. Responde igual que antes."
- Antes de D-15: "Toca la ficha que más se parece a la última de la fila. Sigue hasta ordenar todas. No hay límite de tiempo."
- Resultado sin hallazgos: "No encontramos señales en estas pruebas. Esto no reemplaza un examen completo: si notas molestias, consulta a un optómetra."
