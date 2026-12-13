# ML Kit (reconocimiento de texto, Salud 13.5): el plugin de Flutter hace
# referencia a los modelos de chino, devanagari, japonés y coreano, pero solo
# instalamos el latino (español). Sin esto R8 falla al compilar en release.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
