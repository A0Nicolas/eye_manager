# CVS-Q (Computer Vision Syndrome Questionnaire): contenido extraído

**Fuente:** Seguí MdM, Cabrero-García J, Crespo A, Verdú J, Ronda E. *A reliable and valid questionnaire was developed to measure Computer Vision Syndrome at the workplace.* Journal of Clinical Epidemiology, 2015. DOI: [10.1016/j.jclinepi.2015.01.015](https://doi.org/10.1016/j.jclinepi.2015.01.015)

- Copia de autor (manuscrito aceptado, CORE): https://core.ac.uk/download/32323035.pdf
- PubMed: https://pubmed.ncbi.nlm.nih.gov/25744132/

Este resumen se extrajo del manuscrito aceptado (versión previa a la publicación). Los PDF no se pudieron guardar porque los servidores de descarga (core.ac.uk, rua.ua.es, PubMed Central) bloquean la descarga automática.

## Instrucciones al encuestado

El trabajador indica qué síntomas tiene mientras usa el ordenador en el trabajo. Para cada síntoma marca primero la **frecuencia** y después la **intensidad**. Si la frecuencia es "Nunca", deja la intensidad en blanco.

## Los 16 síntomas

La columna en inglés es la redacción del manuscrito. La columna en español es una traducción mía: el cuestionario se creó en español, pero la redacción original en español no aparece en el texto disponible.

| N.º | Inglés (original del artículo) | Español (traducción) |
| --- | --- | --- |
| 1 | Burning | Ardor |
| 2 | Itching | Picor |
| 3 | Feeling of a foreign body | Sensación de cuerpo extraño |
| 4 | Tearing | Lagrimeo |
| 5 | Excessive blinking | Parpadeo excesivo |
| 6 | Eye redness | Enrojecimiento ocular |
| 7 | Eye pain | Dolor ocular |
| 8 | Heavy eyelids | Pesadez de párpados |
| 9 | Dryness | Sequedad |
| 10 | Blurred vision | Visión borrosa |
| 11 | Double vision | Visión doble |
| 12 | Difficulty focusing for near vision | Dificultad al enfocar de cerca |
| 13 | Increased sensitivity to light | Aumento de la sensibilidad a la luz |
| 14 | Coloured halos around objects | Halos de colores alrededor de los objetos |
| 15 | Feeling that sight is worsening | Sensación de ver peor |
| 16 | Headache | Dolor de cabeza |

## Opciones de respuesta

- **Frecuencia:** Nunca = 0; Ocasionalmente = 1 (episodios esporádicos o una vez por semana); A menudo o siempre = 2 (2 o 3 veces por semana o casi todos los días).
- **Intensidad:** Moderada = 1; Intensa = 2.

## Puntuación

1. Por cada síntoma: frecuencia × intensidad (si la frecuencia es "Nunca", el producto es 0).
2. Recodificar el producto: 0 → 0; 1 o 2 → 1; 4 → 2.
3. Puntuación total = suma de los 16 valores recodificados.
4. **Punto de corte: 6 o más = síndrome visual informático (SVI).**

**A verificar:** con 16 ítems de 0 a 2, el máximo teórico es 32. El manuscrito informa un rango observado de 0 a 24 en el piloto y no da el rango teórico. Conviene comprobarlo en la versión publicada antes de citarlo.

## Validación (piloto con 266 trabajadores; retest con 48)

| Indicador | Valor |
| --- | --- |
| Sensibilidad (corte 6) | 75,0 % |
| Especificidad (corte 6) | 70,2 % |
| AUC | 0,826 (IC 95 % 0,779 a 0,874) |
| Fiabilidad test-retest (CCI) | 0,802 (IC 95 % 0,673 a 0,884) |
| Kappa test-retest (clasificación) | 0,612 |
| Alfa de Cronbach | 0,78 |

Como no hay un patrón de referencia, el criterio de validez fue tener al menos un síntoma dos o tres veces por semana.

## Nota para la app

En eye_manager encaja como pantalla de preguntas antes de la calibración: 16 filas, frecuencia de 3 opciones y la intensidad solo si la frecuencia no es "Nunca". La puntuación es Dart puro y fácil de probar con pruebas unitarias. Las publicaciones posteriores de los autores lo citan con el símbolo ©; para un proyecto académico se cita la fuente, pero si la app se publicara conviene pedir permiso.

## Fuente relacionada

Seguí-Crespo M et al. *CVS-Q teen©: síndrome visual informático en adolescentes y su relación con libros de texto digitales.* Gaceta Sanitaria 2023;37:102264. doi:10.1016/j.gaceta.2022.102264. https://rua.ua.es/dspace/bitstream/10045/128886/1/Segui-Crespo_etal_2023_GacSanit.pdf (es un protocolo: confirma el corte de 6 o más y los 16 síntomas, pero no tiene resultados).
