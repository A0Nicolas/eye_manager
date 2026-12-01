# Protocolo

## Calibración

| Condición | Requisito | Código |
|---|---|---|
| Distancia | 40 cm ± 5 cm | `lib/core/models.dart` |
| Luz | **150 a 450 lx**, límites incluidos | `lib/core/models.dart` |
| Brillo solicitado | ≥ 0,99 | `lib/core/models.dart` |
| Filtros de pantalla | Ninguno detectado | `calibration_screen.dart` |
| Permanencia | 1,5 s cumpliendo todo | `calibration_screen.dart` |

La planificación (ACT-05 y US-02) indica **200 a 500 lx**; el rango se cambió después. Las evaluaciones hechas con rangos distintos no deben mezclarse.

**Distancia** = f_px × 63 mm / separación entre ojos en px, con f_px = ratio focal × lado largo de la imagen. Usa la mediana de hasta 5 muestras (mínimo 3), de 1,5 s de antigüedad como máximo. Rechaza giros mayores de 12° (`yaw`), 25° (`pitch`) o 20° (`roll`). El ajuste con regla a 40 cm puede apartarse hasta un 20 % de la óptica.

**Luz:** mediana de hasta 5 muestras (mínimo 3), cada 200 ms.

**Modo demo:** permite continuar sin cumplir las condiciones y marca el resultado como **no válido**.

## Agudeza, por ojo

- Landolt-C de 4 orientaciones a 40 cm: diámetro de `5′ × 10^LogMAR`, según el dpi.
- De LogMAR 1,0 a 0,0 en pasos de 0,1, con 5 optotipos por línea. Se aprueba con 3 aciertos y se detiene al fallar una línea.
- Resultado: última línea aprobada y su equivalente Snellen, o "peor que 1,0".
- Reducida si es peor que LogMAR 0,1. Internamente se usan décimas enteras.
- Salvo en demo, salir del rango de distancia durante 0,8 s pausa la prueba. Perder el rostro se registra como aviso.

## Refracción, por ojo

- **Dial astigmático:** todas las líneas iguales o la más nítida.
- **Duocromática:** rojo, verde o igual.

## Visión cromática

Una lámina de práctica y 21 puntuadas de un dígito, en orden aleatorio y con 3 s por respuesta. No responder cuenta como fallo.

| Aciertos | Resultado |
|---|---|
| 17 a 21 | Normal |
| 14 a 16 | Repetir |
| 0 a 13 | Sospecha rojo-verde |

Con 13 o menos se muestran 4 láminas de clasificación sin límite de tiempo. El tipo protán o deután exige al menos 3 votos y ninguno contrario; si no, queda "no determinado". Las láminas son propias y **sus umbrales no están validados**.

## Interpretación

| Hallazgo en un ojo | Resultado |
|---|---|
| Agudeza reducida + rojo más nítido | Sospecha de miopía |
| Agudeza reducida + verde más nítido | Sospecha de hipermetropía |
| Agudeza reducida + una línea del dial más nítida | Sospecha de astigmatismo |
| Agudeza reducida sin signos | Causa no determinada |
| Agudeza normal + algún signo | Hallazgo aislado, repetir |

Puede haber más de una sospecha por ojo. La regla del hallazgo aislado es propia del prototipo.

Recomendación, por prioridad:

1. **Derivar:** agudeza reducida en algún ojo o sospecha rojo-verde.
2. **Repetir:** hallazgo aislado, color en 14 a 16 o evaluación no válida.
3. **Sin hallazgos:** el resto.

Una evaluación no es válida si está incompleta, es demo o la distancia, la luz o el brillo no cumplen. En ese caso el titular siempre es "Resultado no válido" y, salvo en demo, no se muestra la clasificación.
