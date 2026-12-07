# 07. Cuenta, términos y envío de resultados a la API

Lo decidió el usuario el 06/12/2026. Contrato de endpoints: `D:\LECTURA\FLUTTER01\documentacion\api_contrato.md`. Backend: `D:\LECTURA\FLUTTER01\eye_manager_api` (FastAPI + PostgreSQL).

## Flujo en la app

1. **Al abrir**:
   - Si `API_URL` no está definida (compilación sin `--dart-define`), se salta la cuenta y la app funciona como antes, solo en local.
   - Si está definida y hay un token guardado, se va al inicio.
   - Si no, se muestra el inicio de sesión.
2. **Inicio de sesión**: correo y contraseña, con los enlaces "Crear cuenta" y "Probar sin cuenta (modo demo)". El modo demo no envía nada.
3. **Registro, paso 1**: correo, contraseña, confirmar contraseña, nombre completo, edad (16–99), sexo (Femenino / Masculino / Otro / Prefiero no decir) y carrera.
4. **Registro, paso 2: términos**:
   - Texto con desplazamiento.
   - Casilla **no premarcada**: "He leído y acepto los términos y condiciones".
   - El botón "Crear cuenta" se activa solo con la casilla marcada.
5. **Inicio con sesión abierta**: "Hola, <nombre>"; menú con "Cerrar sesión" y "Borrar mi cuenta y mis datos". Borrar pide confirmación y llama a `DELETE /me`.
6. **Al terminar una evaluación**:
   - Se guarda en SQLite con `user_id` y `synced = 0`, y se intenta `POST /sessions`.
   - Si falla, la sesión queda "Pendiente" y se reintenta al abrir la app y desde el historial.
   - El historial muestra "Enviado" (icono de nube con check) o "Pendiente" (icono de reloj), siempre con texto.

## Términos y condiciones (versión `2026-12-06`)

> **Términos y condiciones de uso de Eye Manager**
>
> **1. Finalidad académica.** Eye Manager es un prototipo desarrollado con fines exclusivamente académicos para la asignatura Lectura y Escritura de Textos Académicos de la carrera de Tecnologías de la Información de la Universidad de las Fuerzas Armadas ESPE. Los datos se usarán para elaborar un trabajo académico sobre tamizaje visual en estudiantes universitarios.
>
> **2. No es un diagnóstico.** Los resultados son orientativos. La app no reemplaza un examen hecho por un profesional de la salud visual. Si notas molestias o la app te sugiere revisar tu visión, acude a un optómetra u oftalmólogo.
>
> **3. Datos que se recogen.**
> - Tu correo, nombre, edad, sexo y carrera.
> - Las respuestas del cuestionario de síntomas.
> - Los resultados de las pruebas visuales (agudeza, color, enfoque).
> - Las condiciones de la prueba (distancia, luz) y la fecha.
>
> No se guardan fotos ni video de la cámara: la cámara solo mide la distancia en el teléfono.
>
> **4. Datos de salud.** Los resultados visuales son datos sensibles según la Ley Orgánica de Protección de Datos Personales del Ecuador (Arts. 4, 25 y 26). Solo se tratan con tu consentimiento explícito, que das al marcar la casilla.
>
> **5. Uso y acceso.** Solo el equipo del proyecto (Nicolás García y Rashell Pinos, Grupo 5) y el docente de la asignatura acceden a los datos. Para el informe académico se usan datos agregados o anonimizados; nunca se publica tu nombre ni tu correo. Los datos no se venden ni se ceden a terceros.
>
> **6. Conservación.** Los datos se conservan hasta el cierre del periodo académico y luego se eliminan o anonimizan.
>
> **7. Tus derechos.** Puedes retirar tu consentimiento y borrar tu cuenta con todos tus datos en cualquier momento desde la app ("Borrar mi cuenta y mis datos"). Es gratuito y tan sencillo como registrarte (LOPDP, Art. 8). También puedes pedir acceso, rectificación o eliminación escribiendo al equipo del proyecto.
>
> **8. Seguridad.** La contraseña se guarda cifrada (argon2) y la comunicación con el servidor usa HTTPS.
>
> **9. Participación voluntaria.** Participar es voluntario y no afecta tus calificaciones.

La constante `termsVersion = '2026-12-06'` va en `lib/features/auth/domain/terms.dart`, junto con el texto. Si el texto cambia, cambia también la versión, y el servidor rechaza las versiones viejas.

## Privacidad técnica

- **Token**: JWT en `flutter_secure_storage`.
- **Producción**: HTTPS obligatorio. Para pruebas en la red local se permite HTTP solo en compilaciones de depuración, con `android:usesCleartextTraffic` limitado a la variante `debug` en `android/app/src/debug/AndroidManifest.xml`.
- **Envío**: el `payload` que se envía es el JSON de `session_codec`, más `questionnaire.score` calculado.
