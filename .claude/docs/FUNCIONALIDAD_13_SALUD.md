# Funcionalidad 13: Salud (cámara guiada, informes, recetas y medicinas)

Especificación y decisiones: [BACKLOG § Funcionalidad 13](./BACKLOG.md). Casos de prueba:
[manual-test-cases/FUNCIONALIDAD_13_SALUD.md](./manual-test-cases/FUNCIONALIDAD_13_SALUD.md).

## Regla de oro

La app **solo lee** lo que ya escribió el médico o el fabricante. Nunca recomienda, diagnostica,
sugiere dosis ni compara medicinas. **Ante la duda, dice que no se lee:** un nombre o una dosis
mal leídos es el peor fallo posible.

Cómo se cumple en el código (no depende solo de que la IA obedezca):

| Riesgo | Protección |
|---|---|
| La IA "adivina" un nombre | El prompt exige `legible: false` si el nombre o la dosis no se leen con seguridad |
| Se lee en voz alta una lectura dudosa | Si `legible` es false, **la app no lee nada de lo que dijo la IA**: solo el motivo y cómo repetir la foto, con frases fijas (`ReadingProblem.guidance`) |
| La respuesta no es JSON | Se trata como no legible (el lector de fotos 6.4, en cambio, lee el texto suelto) |
| Falta remitir al profesional | La frase final la añade la app, no la IA: *"Confírmalo con tu médico o farmacéutico."* (medicinas y recetas) o *"Si tienes dudas, coméntalo con tu médico."* (informes y análisis) |
| Preguntas de dosis o diagnóstico | El prompt solo permite responder con lo que pone la foto; si no lo pone, remite al médico o farmacéutico |
| La persona lo olvida | Aviso fijo en pantalla: *"Solo leo lo que pone. No doy consejos médicos."* |

## Cómo se usa

Menú **5 · Salud** (o por voz):

| Opción | Voz | Qué hace |
|---|---|---|
| 5 → 1 Leer informe o receta | "lee el informe", "lee la receta", "lee los análisis" | Cámara guiada → lectura con IA → preguntas |
| 5 → 2 Leer medicina | "qué medicina es esta", "qué pastilla es", "lee la caja", "para qué sirve esta pastilla" | Igual, con instrucciones para envases |
| 5 → 3 Mis fotos de salud | "mis fotos de salud", "mis medicinas", "mis recetas", "mis informes" | Lector de fotos (6.4) solo con los álbumes de Salud |

1. La app dice *"Vamos a hacer una foto a la medicina."* y abre la **cámara guiada**.
2. La cámara explica cómo colocar el objeto y avisa por voz mientras se apunta.
3. Botón enorme **Hacer foto** → sin pedir confirmación (quien casi no ve no puede juzgar la foto; si no se lee,
   lo dice la lectura): *"Foto hecha. Leyendo, un momento."* → se lee lo que pone + frase final.
4. **Atrás** (gesto o botón del sistema) en la lectura **repite la foto**; atrás otra vez en la cámara vuelve al
   menú. El botón **Volver** de arriba va directo al menú.
5. Si no se lee bien: *"No se lee bien. Está borroso. Mantén el móvil quieto... Toca Otra foto para intentarlo de nuevo."*
6. Con la lectura hecha: **Preguntar sobre lo que pone** (mantener pulsado), **Repetir**, **Otra foto** y **Guardar**.

Sin internet también funciona (13.5): ver [Sin internet](#sin-internet-135).

## Cámara guiada (13.0): módulo reutilizable

`GuidedCameraScreen.capture(context, CaptureSubject)` → `Future<Uint8List?>` (JPEG enderezado, lado mayor
1568 px). No sabe nada de salud: recibe qué se fotografía (`CaptureSubject`: título y explicación inicial)
y devuelve la foto. Para otra funcionalidad (cartas, facturas, etiquetas...) basta con crear otro
`CaptureSubject`.

| Pieza | Archivo |
|---|---|
| Pantalla (vista previa, avisos, linterna, Hacer foto) | `lib/screens/guided_camera_screen.dart` |
| Medidas de cada fotograma (luz, nitidez, movimiento) | `lib/services/camera/frame_quality.dart` |
| Cuándo hablar (estable 1,2 s, mínimo 3 s entre avisos, repetir cada 8 s, "ya se ve bien" una vez) | `lib/services/camera/capture_hint_advisor.dart` |
| Enderezar (EXIF), reducir y comprimir la foto (en otro isolate) | `lib/services/camera/photo_processing.dart` |
| Umbrales y tiempos | `lib/config/guided_camera_config.dart` |

### Avisos en vivo

Se analiza un fotograma cada 250 ms, solo el **centro** (60 %) y muestreado (unos milisegundos). Todo
local, sin internet. De más a menos importante:

| Aviso | Cuándo | Lo que dice |
|---|---|---|
| Poca luz | brillo medio < 60 | *"Hay poca luz. Busca más luz o toca el botón Linterna."* |
| Demasiado brillo | brillo medio > 235 | *"Hay demasiado brillo. Inclina un poco el móvil."* |
| Movimiento | diferencia media con el fotograma anterior > 12 | *"Mantén el móvil quieto."* |
| Borroso | nitidez (varianza del laplaciano) < 400 | *"No se ve nítido. Aleja un poco el móvil y mantenlo quieto."* |
| Sin letras | el reconocimiento de texto no ve nada | *"No veo letras. Apunta a la parte escrita."* |
| Muy cerca | líneas cortadas por los dos lados | *"Está muy cerca y se corta. Aleja un poco el móvil."* |
| Se corta | una línea a menos del 2 % de un borde | *"Se corta por la izquierda. Mueve el móvil un poco a la izquierda."* (y derecha, arriba, abajo) |
| Letra pequeña | alto mediano de línea < 2,5 % del lado corto | *"Las letras se ven pequeñas. Acerca un poco el móvil."* |
| Bien | nada de lo anterior | *"Ya se ve bien. Toca el botón grande para hacer la foto."* + vibración |

"Borroso" también salta si delante no hay nada con letras (una mesa lisa).

Los avisos de **encuadre** (sin letras, se corta, letra pequeña) salen del **reconocimiento de texto del
teléfono** (ML Kit) sobre la vista previa, cada 0,9 s y solo en Android (`lib/services/camera/text_framing.dart`).
Son la parte menos fiable: dependen de que se reconozca el texto. La calidad (luz, movimiento, nitidez) manda:
con mala imagen no se mira el encuadre. Si el reconocimiento falla, siguen los avisos de calidad.

### Afinar los umbrales

Los valores salen de pruebas sintéticas: **hay que afinarlos con papeles y cajas reales**. Para ver las
medidas en la propia cámara:

```bash
flutter build apk --release --dart-define=CAMERA_DEBUG=true
```

Abajo a la izquierda aparece `luz · nitidez · mov`. Apunta a un papel bien iluminado, a uno en penumbra,
mueve el móvil y desenfoca (muy cerca) para ver los valores, y cámbialos sin tocar código:

```bash
--dart-define=CAMERA_DARK_BELOW=50 --dart-define=CAMERA_SHARP_MIN=300 --dart-define=CAMERA_MOTION_MAX=15
```

### Detalles técnicos

- Paquete `camera` (CameraX en Android), resolución ~1080p (`ResolutionPreset.veryHigh`), sin audio,
  formato YUV420: solo se usa el canal de luminancia.
- Antes de hacer la foto se para el análisis (algunos teléfonos no admiten vista previa + análisis + foto a la vez).
- CameraX guarda la orientación como dato EXIF: la foto se endereza antes de enviarla (paquete `image`).
- La cámara se libera al salir de la app y se vuelve a abrir al volver.
- **Compilación:** la revisión de lint de release se cuelga analizando el plugin de cámara con AGP 9
  (fallo de lint). Se desactivó solo esa revisión (`lint { checkReleaseBuilds = false }` en
  `android/app/build.gradle`); `flutter analyze` sigue revisando el código Dart.

## Lectura con IA (13.1 y 13.2)

| Pieza | Archivo |
|---|---|
| Instrucciones (regla de oro, informe/receta/análisis, medicina, preguntas) | `lib/prompts/health_reader_prompt.dart` |
| Respuesta `{legible, problem, kind, text}`, consejos fijos, frase final | `lib/models/health_reading.dart` |
| Llamada a la IA (mismo proveedor y caché que el lector de fotos, `VISION_*`) | `lib/services/health_reader_service.dart` |
| Estado de la pantalla, preguntas | `lib/providers/health_reader_provider.dart` |
| Pantalla | `lib/screens/health_reader_screen.dart` |
| Grabar una pregunta por voz (reutilizable) | `lib/services/spoken_question_recorder.dart` |
| Botón "mantén pulsado para preguntar" (compartido con el lector de fotos) | `lib/widgets/hold_to_talk_button.dart` |

Motivos de "no se lee" (`problem`): `blurry`, `dark`, `glare`, `cut_top|bottom|left|right`, `too_far`,
`too_close`, `rotated`, `other_side` (no se ve la cara con el nombre), `handwriting`, `not_found`.

**Coste:** una llamada con imagen por foto, más una por pregunta (la foto va en caché). Igual que el lector
de fotos ([6.4](./FUNCIONALIDAD_6.4_LECTOR_FOTOS.md)).

## Sin internet (13.5)

Decidido con el usuario: **se permite leer sin internet, también las medicinas, siempre con un aviso antes,
cada vez**. Sin conexión la cámara funciona igual y la foto se lee con el **reconocimiento de texto del
teléfono** (Google ML Kit, alfabeto latino; el modelo va dentro de la app, no necesita internet ni Google Play):

1. Antes de leer nada: *"No tengo internet. Voy a leerte solo el texto que reconozco en la foto. Puede que no
   sea fiable y que falten o sobren palabras. Confírmalo con tu médico o farmacéutico."*
2. El texto **tal cual**, línea a línea. Las unidades detrás de un número se dicen como se leen ("500 mg" →
   "500 miligramos"). **Una palabra dudosa** (confianza < 0,5, solo Android) se dice como dudosa:
   *"(dudosa: Paracetrnol)"*. Nunca se corrige ni se completa.
3. Cierre: *"Esta lectura puede tener errores. Cuando haya internet, toca Leer con internet."*
4. Sin preguntas ni explicaciones (el botón "Preguntar" no aparece).
5. Si no se reconoce texto: *"No tengo internet y no he podido leer el texto de esta foto. Cuando vuelva la conexión, toca
   Leer con internet y te la leo."* No se pide repetir la foto: sin internet el reconocimiento es limitado y repetir
   solo frustraría.
6. Cuando vuelve la conexión: *"Ya hay internet. Toca Leer con internet para una lectura más fiable."* y aparece
   el botón **Leer con internet** (la misma foto, con la IA).

También se usa si la IA falla **por la red** a mitad de la lectura (sin diálogo de error: se lee igualmente).

Calidad esperable: bien con texto impreso claro (cajas, informes impresos); peor con letra estilizada y
blísteres con brillo; **mal con letra a mano**. No interpreta nada (no sabe qué es un valor fuera de rango).

| Pieza | Archivo |
|---|---|
| Reconocimiento de texto (fotos JPEG y fotogramas NV21) | `lib/services/ocr/on_device_text_recognizer.dart` |
| Aviso, texto con dudosas, unidades, cierre | `lib/models/offline_reading.dart` |

**Compilación:** ML Kit añade ~30 MB a la APK universal (librerías nativas por arquitectura) y necesita reglas
de R8 (`android/app/proguard-rules.pro`): conservar las clases de ML Kit (las busca por reflexión; sin la regla, en
release falla al arrancar y nunca reconoce nada) e ignorar que el plugin menciona los modelos de chino, japonés, coreano y
devanagari, que no se instalan.

## Guardar y volver a leer (13.3)

- Botón **Guardar** en la lectura (con internet o sin él). Es una acción del usuario: **no se guarda nada solo**.
- **La primera vez se pregunta** (con voz y diálogo): *"La foto se guardará en la galería del teléfono, en un álbum de
  Lamb. Si tienes copia de las fotos en la nube, como Google Fotos, también se guardará allí. ¿La guardo?"*
  La respuesta afirmativa se recuerda (Hive, `settings` → `health_save_consent_v1`).
- Álbumes planos: **Lamb Informes**, **Lamb Recetas**, **Lamb Medicinas**, según lo que leyó la IA; sin internet, según la
  opción del menú. Android: `Pictures/Lamb Medicinas` (sin permiso extra desde Android 10). iOS: álbum con ese nombre.
  Nombre del archivo: `Medicina 2026-12-13 10.30.05.jpg`.
- *"Foto guardada en el álbum Lamb Medicinas. Para verla, ve a Mis fotos de salud."* El botón pasa a **Guardada**.
- **5 → 3 Mis fotos de salud** abre el lector de fotos (6.4) solo con esos álbumes, de la más reciente a la más
  antigua. Las instrucciones de la IA llevan la regla de oro añadida (`HealthReaderPrompt.galleryAddendum`):
  solo leer, no adivinar nombres ni dosis, terminar con "confírmalo con tu médico o farmacéutico".

| Pieza | Archivo |
|---|---|
| Álbumes, guardar, permiso de la primera vez | `lib/services/health_photo_store.dart` |
| Lector de fotos filtrado por álbumes | `PhotoManagerGalleryService(albumNames: ...)` en `lib/services/gallery_service.dart` |

## Privacidad

- Sin internet, el texto se reconoce **en el propio teléfono**: no sale nada.
- Con internet, la foto (informe, receta o medicina) y las preguntas se envían a la IA (Anthropic) **solo al leerla**. No se
  guardan en el teléfono ni en ningún servidor de lamb: al salir de la pantalla se pierden.
- Son **datos de salud**: la declaración de privacidad de `CLAUDE.md` ya lo dice. Avisar a los testers.
- Guardar en la galería solo si el usuario toca **Guardar**, y la primera vez se avisa de que la foto queda en la
  galería y, si la hay, en la copia en la nube.

## Pendiente

- [x] 13.5 Sin internet: reconocimiento de texto en el teléfono con el aviso previo, y avisos de encuadre en vivo
- [ ] Avisos de encuadre en iOS (ML Kit necesita fotogramas BGRA; ahora solo Android)
- [x] 13.3 Guardar las fotos en álbumes y "Mis fotos de salud"
- [ ] 13.1 Informes de varias páginas
- [ ] 13.0 Disparo automático cuando la imagen sea nítida (cuando los umbrales estén afinados)
- [ ] Afinar umbrales en varios teléfonos; probar con TalkBack
