# Estado

## Avance

Alcance acordado del prototipo: funcionalidad hasta **ACT-13** (1 de diciembre de 2026).

| Actividades | Contenido | Estado |
|---|---|---|
| ACT-01 a ACT-03 | Base, arquitectura y navegación | Implementado en Flutter, sin Room. Recorrido completo en el teléfono sin verificar |
| ACT-04 y ACT-05 | Distancia, brillo y luz | Implementado; la luz difiere de la planificación |
| ACT-06 | Prueba en varios teléfonos | Pendiente |
| ACT-07 y ACT-08 | Agudeza | Implementado |
| ACT-09 | Refracción | Implementado |
| ACT-10 | 21 láminas | Implementado, umbrales sin validar |
| ACT-11 | Protán/deután | Implementado; contraste en LCD y OLED sin comprobar |
| ACT-12 y ACT-13 | Clasificador y resultado | Implementado |
| ACT-14 a ACT-16 | Base de datos y CSV | Fuera de este alcance |
| ACT-17 | Flujo guiado | Instrucciones y flujo ya incluidos; revisión pendiente |
| ACT-18 a ACT-20 | Piloto, correcciones y APK final | Pendiente |

## Verificado

- `flutter analyze`: sin problemas (1 dic 2026).
- `flutter test`: 749 de 749 pruebas aprobadas (1 dic 2026).
- Cámara en el SM A075M: funciona con el APK de las 00:24, según el usuario.
- Revisión independiente del código, hecha por un agente de IA: 15 hallazgos (4 altos, 7 medios y 4 bajos). Se corrigieron los 4 altos y 6 de los 7 medios; el del brillo, solo en parte, porque Android no permite medirlo.

Las pruebas automáticas no comprueban la exactitud óptica ni clínica.

## Sin verificar

- El rango de 150 a 450 lx en el teléfono.
- El recorrido completo en el teléfono.
- La distancia medida frente a una regla a 40 cm.
- El tamaño físico de los optotipos (LogMAR 1,0 ≈ 5,82 mm).
- Las láminas con personas y frente a láminas de referencia.
- La letra ampliada en el teléfono.
- Otros teléfonos.

## Limitaciones

- A 40 cm, una miopía leve puede no detectarse.
- La resolución de la pantalla limita la medida entre LogMAR 0,0 y 0,2.
- La distancia supone 63 mm entre pupilas, que varía con cada persona.
- El ajuste con regla admite un ±20 %, que es amplio.
- El brillo se solicita, pero no se mide; los filtros de pantalla no siempre se pueden leer.
- En color, la distancia y la luz solo se comprueban al empezar.
- El suavizado puede favorecer las líneas horizontales y verticales del dial.

## Próximos pasos

1. Aplicar la corrección de R8 y recompilar ([desarrollo.md](desarrollo.md#cámara-y-r8-en-release)).
2. Restaurar las dos entradas de prueba alteradas.
3. Decidir si la planificación adopta 150 a 450 lx.
4. Completar las comprobaciones físicas anteriores.
5. Continuar con ACT-14 a ACT-16: persistencia y CSV.
