# 01. Estado actual del repositorio

Revisado el 01/12/2026 sobre `A0Nicolas/eye_manager`, commit `4058d82` ("Primer commit"). Unas 7.700 líneas de Dart en `lib/` y 749 pruebas que pasan.

La base técnica es buena (calibración, escalado de optotipos por dpi real, láminas generadas con colorimetría, reglas de validez). Lo débil es el **diseño psicofísico** de las pruebas: cada una entrega una sola respuesta o una línea aprobada, y por eso el resultado final es casi binario.

## Flujo actual

`lib/app/session_flow.dart`: calibración → agudeza OD → agudeza OI → refracción OD → refracción OI → control de distancia y luz → color (ambos ojos) → resultado. La sesión vive solo en memoria (`SessionResult`).

## Módulos

| Módulo | Qué hace hoy | Debilidad |
| --- | --- | --- |
| Calibración (`features/calibration`) | Distancia con ML Kit (DIP 63 mm, 40 ± 5 cm), ajuste con regla, brillo al máximo, sensor de luz 150 a 450 lx, filtros de pantalla, modo demo | Ninguna. **No se toca** |
| Agudeza (`features/acuity`) | Landolt C de 4 orientaciones a 40 cm. Escalera de LogMAR 1,0 a 0,0 en pasos de 0,1; 5 optotipos por línea; aprueba con 3; se detiene en la primera línea fallada | Azar 25 %: adivinando se aprueba una línea ~10 % de las veces (con 8 orientaciones baja a ~1,6 %). Hasta 55 optotipos por ojo. Sin crédito por optotipo, sin ensayos de control, sin repetición |
| Refracción (`features/refraction`) | Dial de 12 radios (una respuesta) y duocromática rojo/verde (una respuesta) | Una respuesta subjetiva sin fiabilidad conocida; el suavizado favorece líneas H/V; la duocromática depende del panel y de la acomodación a 40 cm |
| Color (`features/color_vision`) | 21 láminas pseudoisocromáticas generadas (Viénot 1999), 3 s por lámina, ≥ 17 normal, ≤ 13 sospecha; 4 láminas protán/deután | Láminas propias con los umbrales del Ishihara de 38 láminas, que no se transfieren; sin severidad; colores no calibrados al panel |
| Interpretación (`features/interpretation`) | Agudeza > 0,1 = reducida; rojo = miopía, verde = hipermetropía, dial = astigmatismo | Resultado binario, sin incertidumbre ni fiabilidad |
| Resultado (`features/result`) | Recomendación (derivar / repetir / sin señales), datos por ojo, color, condiciones, limitaciones | No se guarda, no se exporta |

## Agudeza a 40 cm

La app mide **agudeza de cerca**. Una miopía de hasta unas −2,50 D tiene su punto remoto a 40 cm o más lejos, y un estudiante hipermétrope joven acomoda. Por eso no detecta bien la miopía leve ni la hipermetropía, y a partir de los 40 años se confunde con presbicia. El informe debe decirlo así y no presentarlo como agudeza de lejos.

## Diferencias entre documentos y código

- El diagrama UML muestra backend FastAPI + PostgreSQL y calibración en Python. El código es todo Dart en el teléfono, sin backend. Las especificaciones de esta carpeta asumen **solo teléfono**.
- La planificación (xlsx) habla de Kotlin + Jetpack Compose + Room. La app es Flutter, así que la base local es `sqflite`.
- La planificación fija la luz en 200 a 500 lx; el código usa 150 a 450 lx. No se cambia (es calibración); conviene corregir el documento.
