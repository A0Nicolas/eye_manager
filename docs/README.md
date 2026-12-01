# Eye Manager: documentación

Estado del proyecto al **1 de diciembre de 2026**, sobre el commit `4058d82`.

Eye Manager es un prototipo Android en Flutter para el **tamizaje visual orientativo** de estudiantes universitarios. Evalúa agudeza visual, signos refractivos y visión cromática rojo-verde. **No es un diagnóstico** ni sustituye un examen profesional.

Todo el procesamiento es local: las imágenes de la cámara se analizan en el teléfono. El manifiesto principal quita el permiso de Internet; el de debug lo conserva porque `flutter run` lo necesita.

| Documento | Contenido |
|---|---|
| [arquitectura.md](arquitectura.md) | Estructura, flujo de sesión y código nativo |
| [protocolo.md](protocolo.md) | Calibración, pruebas, umbrales y clasificación |
| [desarrollo.md](desarrollo.md) | Compilación, parámetros y problemas conocidos |
| [estado.md](estado.md) | Avance, verificación, pendientes y limitaciones |

> **Antes de compilar en release:** en el commit documentado, R8 rompe la detección de rostros. Ver [desarrollo.md](desarrollo.md#cámara-y-r8-en-release).
