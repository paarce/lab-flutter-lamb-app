# ML Kit (reconocimiento de texto, Salud 13.5): el plugin de Flutter hace
# referencia a los modelos de chino, devanagari, japonés y coreano, pero solo
# instalamos el latino (español). Sin esto R8 falla al compilar en release.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit encuentra sus componentes por reflexión. Si R8 los renombra o los
# quita, el reconocimiento de texto falla al arrancar en release
# (NullPointerException en google_mlkit_text_recognizer) y nunca reconoce nada.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.odml.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
