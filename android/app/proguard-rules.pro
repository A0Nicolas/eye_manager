# ML Kit (detección de rostro para medir la distancia). R8 quitaba los
# constructores de los registrars que ML Kit crea por reflexión, y en release
# la cámara abría pero el detector no arrancaba ("No se pudo usar la cámara").
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
-dontwarn com.google.mlkit.**
