# 02. Fundamentos clínicos y fuentes

Resumen del informe "Pruebas visuales validadas para Eye Manager" (01/12/2026). Cada umbral que se programe debe citar una de estas fuentes en un comentario, o decir "regla propia del prototipo".

## Agudeza visual

| Formato | Azar por ensayo | Puntuación validada | Notas |
| --- | --- | --- | --- |
| ETDRS, letras Sloan | 10 % | 5 por línea, 0,1 LogMAR por línea, **0,02 LogMAR por letra** | Teclado de 10 letras |
| Landolt C (ISO 8596) | 4 → 25 %; 8 → 12,5 % | Igual que ETDRS, o adaptativa | Ya implementado; pasar a 8 orientaciones |
| E direccional (Peek Acuity) | 25 % | Validado contra ETDRS | Respuesta por deslizamiento |
| FrACT (adaptativo) | Landolt 8 | Best PEST, 18 ensayos, IC 95 % por bootstrap | El más preciso por ensayo; código GPL |

- **Puntuación letra a letra**: LogMAR = 1,1 − 0,02 × aciertos totales (carta de 5 por línea desde 1,0). La variabilidad test-retest baja de 0,06–0,15 LogMAR (por líneas) a ~0,04 (letra a letra). [Fülep et al. 2019, TVST](https://pmc.ncbi.nlm.nih.gov/articles/PMC6472432)
- **FrACT**: 4 primeros ensayos grandes fijos; cada 6.º desde el 12 es un "bonus" a 1,6 × umbral; umbral al punto medio entre 100 % y azar (56,25 % con 8 opciones); corrección DIN/ISO +0,05 LogMAR; IC 95 %. [Manual de FrACT](https://michaelbach.de/fract/manual.html)
- **Peek Acuity** (Android, 300 adultos): test-retest ±0,029 LogMAR, diferencia media 0,07 frente a ETDRS, 77 s. [Bastawrous et al. 2015, JAMA Ophthalmol](https://www.pubmed.gov/26720028/)
- Metaanálisis de apps en smartphone: sensibilidad 0,86, especificidad 0,91, AUC 0,92 para detectar deficiencia visual; sin estudios en adultos de 22 a 54 años. [Suo et al. 2022, JMIR mHealth](https://mhealth.jmir.org/2022/2/e26275)
- Los optotipos de resolución (E, Landolt C) pueden sobrestimar la agudeza frente a letras. Una app propia no hereda la validación de otra.

### Umbrales

| Criterio | Umbral | Fuente |
| --- | --- | --- |
| Visión normal | LogMAR 0,0 (20/20) | [EyeWiki, AAO](https://eyewiki.aao.org/Visual_Acuity_Testing_in_Adults) |
| Derivar | **Peor que 6/12 (LogMAR > 0,3)** | [RACGP](https://www.racgp.org.au/clinical-resources/clinical-guidelines/key-racgp-guidelines/view-all-racgp-guidelines/national-guide/eye-health-and-vision/visual-acuity) |
| OMS / CIE-11 leve o ninguna | Mejor que 6/18 (LogMAR < 0,5) | [OMS / CIE-11](https://en.wikipedia.org/wiki/Visual_impairment) |
| OMS / CIE-11 moderada | 0,5 a 1,0 | ídem |
| Deficiencia de visión cercana | Peor que N6 / M 0,8 a 40 cm | ídem |
| Diferencia entre ojos | ≥ 0,2 LogMAR (2 líneas) | Práctica clínica habitual; **regla propia**: no hay guía de adultos que lo fije |

## Sensibilidad al contraste

- **Pelli-Robson**: tripletes de igual contraste, pasos de 0,15 logCS; el umbral es el triplete más tenue con 2 de 3 aciertos. [Instrucciones Pelli-Robson](https://precision-vision.com/wp-content/uploads/2021/10/b2f0f8ad-pelli-robson-instructions.pdf)
- **PeekCS** (E direccional, 15 niveles): r = 0,94; límites de acuerdo −0,27 a 0,29 logCS frente a Pelli-Robson; 45 s. [Habtamu et al. 2019, TVST](https://pmc.ncbi.nlm.nih.gov/articles/PMC6743644/)
- Pantallas de 8 bits no llegan a logCS ≈ 2,0 sin dithering. Rango razonable: **0 a 1,65 logCS**, declarado en el informe. Corte orientativo de derivación: **< 1,5 logCS** (validar con normas por edad, Beck et al. 1993).

## Visión del color

- Láminas tipo Ishihara en apps: Eye2Phone sensibilidad 100 %, especificidad 95 %; otra app (CVT) especificidad 55 %. [Optom Vis Sci 2016](https://pubmed.ncbi.nlm.nih.gov/27092927/). Las láminas propias no deben llamarse "Ishihara" y su corte es **regla propia**.
- **Farnsworth D-15** en iPhone: r = 0,99 frente al físico, sensibilidad 100 %, especificidad 99,5 % (piloto, un modelo). [Thammakumpee et al. 2025](https://www.dovepress.com/agreement-between-the-smartphone-application-farnsworth-d-15-test-and--peer-reviewed-fulltext-article-OPTH)
- **Puntuación Vingrys y King-Smith (1988)**: vectores de diferencia en CIELUV entre fichas consecutivas; ángulo de confusión ≈ +3° a +17° protán, −4° a −11° deután, < −70° tritán; **C-index > 1,78 = defecto**. [Vingrys y King-Smith 1988](https://core.ac.uk/download/357311913.pdf). Coordenadas de fichas y funciones de referencia: [paquete R CVD](https://search.r-project.org/CRAN/refmans/CVD/html/Color.Vision.VingrysAndKingSmith.html).
- Condiciones: desactivar filtro de luz azul / modo lectura; brillo al máximo (la calibración ya lo fija).

## Rejilla de Amsler

Digital (PocDoc, tableta): ICC 0,98 con papel; para DMAE sensibilidad 51 %, especificidad 100 %. Útil como prueba rápida de **alta especificidad y baja sensibilidad**. [Boon et al. 2024, Ophthalmol Ther](https://link.springer.com/article/10.1007/s40123-024-00910-5)

## Dial astigmático y duocromática

No hay validación en pantalla; la duocromática depende del espectro del panel. **Se conservan solo como dato orientativo y no cambian la recomendación.**

## Síntomas por pantallas: CVS-Q

16 síntomas; frecuencia × intensidad; corte **≥ 6** = síndrome visual informático; sensibilidad 75 %, especificidad 70 %, ICC 0,80; validado en español. [Seguí et al. 2015, J Clin Epidemiol](https://core.ac.uk/download/32323035.pdf). Antes de programarlo, verifica en el artículo el texto exacto de los ítems, la recodificación y el rango total, y su licencia de uso.

## Repositorios de referencia

| Repositorio | Licencia | Uso |
| --- | --- | --- |
| [michaelbach/FrACT10](https://github.com/michaelbach/FrACT10) | GPL-3.0 | Best PEST, Landolt 8, contraste con dithering, IC 95 %. Leer y reimplementar, no copiar |
| [PsychoJS QuestHandler](https://psychopy.github.io/psychojs/QuestHandler.html) / [PsychoPy staircase](https://psychopy.org/_modules/psychopy/data/staircase.html) | Abierto | Escalera QUEST con parámetros documentados; fácil de portar a Dart |
| [vpclab/QuickCSF](https://github.com/vpclab/QuickCSF) | GPL-3.0 | Curva de contraste completa (opcional) |
| [ishihara (PyPI)](https://pypi.org/project/ishihara/) | MIT | Generación documentada de láminas pseudoisocromáticas |
| [Paquete R CVD](https://search.r-project.org/CRAN/refmans/CVD/html/Color.Vision.VingrysAndKingSmith.html) | CRAN | Datos D-15 y Vingrys-King-Smith para casos de prueba |
| [skylightlim/oculus](https://github.com/skylightlim/oculus) | MIT | Landolt C con escalera en Kotlin, 34 pruebas JVM |
| [vision_scanner_flutter](https://github.com/pradeepsambamurthy/vision_scanner_flutter) | No indicada | Ideas de accesibilidad (instrucciones habladas) |
| [vachart](https://github.com/manu-mannattil/vachart), [Visual-Acuity-Fonts](https://github.com/black7375/Visual-Acuity-Fonts) | Varias | Fuentes Sloan si se añaden letras |

## Fase 3 (07/12/2026): cambios de pruebas

- **Dial astigmático y duocromática retirados**: a 40 cm y sin niebla casi nadie ve diferencias, así que no aportaban (hallazgo en el teléfono). Solo se leen en sesiones antiguas.
- **Sensibilidad al contraste** en su lugar: C de Landolt de 2,85° a 40 cm, logCS 0,00–1,95 en pasos de 0,15 (Pelli, Robson y Wilkins 1988). Deriva < 1,50 (Leat, Legge y Bullimore 1999); 1,50–1,64 es solo nota (Elliott 1990; Mäntyjärvi y Laitinen 2001). Gris con sRGB y bit-stealing (Tyler 1997). Fuentes completas: `documentacion/investigacion_contraste.md`.
- **Color**: cribado corto con números + escalera de saturación por eje al estilo HRR 4.ª ed. (Bailey 2004; Cole 2006), que tipifica y gradúa mejor que contar errores de láminas de doble cifra (Birch 1997; Rodriguez-Carmona 2012). Se quitó la prueba de la C en anillos (CCT). Fuentes: `documentacion/investigacion_tipo_daltonismo_laminas.md`.
- **Luz**: no se mide; la evaluación se hace en aula (decisión autorizada).
