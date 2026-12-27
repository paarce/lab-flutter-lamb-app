# Funcionalidad 6.4: Lector de Fotos de la Galería

**Estado:** Fase 1 (lectura automática) y Fase 2 (preguntas por voz + zoom) implementadas. Pendiente: pruebas manuales con TalkBack.
**Plataforma:** Android 7.0+ (API 24+)
**Ramas:** `feature/7-gallery-image-reader` (Fase 1), `feature/8-image-reader-phase-2` (Fase 2 + capa de IA unificada)

> **Proveedor de IA (desde el 27 dic 2026): Gemini.** Anthropic no da servicio en Venezuela, donde
> está quien usa la app, así que el proveedor por defecto es **Gemini 3.8 Flash** (`gemini-3.8-flash`)
> por el endpoint compatible con OpenAI de Google. La key es `Secrets.geminiApiKey` (con **facturación
> activada**: en el plan gratuito Google puede usar el contenido para mejorar sus productos, y aquí son
> fotos de salud). Claude sigue disponible con `--dart-define=VISION_PROVIDER=anthropic` (y
> `COMMANDS_LLM_PROVIDER=anthropic`). Lo que dice este documento de Anthropic (costes, caché, privacidad)
> aplica solo con ese proveedor; con Gemini el razonamiento no se puede apagar (se pide `reasoning_effort: low`
> y se da 1.500 tokens de margen sobre `max_tokens`).

---

## 1. Qué hace

El usuario abre **"Leer mis fotos"** desde la pantalla principal (botón grande o comando de voz) y:

1. La app pide permiso para ver las fotos (diálogo del sistema).
2. Muestra las fotos a **pantalla completa**, de la más reciente a la más antigua.
3. El usuario **desliza** (o usa los botones **Anterior / Siguiente**) para cambiar de foto.
4. Si se queda en una foto **2 segundos** (configurable), la app avisa *"Leyendo la foto, un momento"*, la envía a la IA y **lee en voz alta** lo que contiene:
   - **Captura de chat:** *"Es una captura de un chat de WhatsApp con María. María dice: ..."*
   - **Foto:** *"Es una foto de una persona en un paisaje de montaña..."*
   - **Resultados médicos:** *"Son los resultados de un análisis de sangre del 3 de mayo. Glucosa: 110 miligramos por decilitro, está por encima del rango normal..."*
   - **Documento / informe:** lee todo el texto relevante (diagnóstico, indicaciones, dosis, fechas).
5. El texto también se muestra en un panel grande (24sp) bajo la foto, con el tipo de imagen.
6. **Fase 2:** con la foto ya leída aparece **"Preguntar sobre la foto"**. El usuario pregunta por voz (*"¿cuánto sale el colesterol?"*, *"¿a qué hora es la cita?"*) y la app responde en voz alta sobre esa misma foto. Las preguntas y respuestas se van añadiendo al panel.

### Controles

| Control | Acción |
|---|---|
| Deslizar / **Anterior** / **Siguiente** | Cambia de foto. Detiene la lectura en curso. |
| Botón central | Cambia según el estado: **Leer foto** (sin esperar) · **Leyendo** · **Detener** · **Repetir** · **Reintentar** |
| **Ocultar texto** (barra superior) o tocar la foto | Muestra la foto completa sin el panel |
| **Preguntar sobre la foto** (Fase 2) | **Mantener pulsado** mientras se habla y soltar al terminar, o **tocar** para empezar y tocar otra vez para enviar. Con TalkBack: doble toque para empezar, doble toque para enviar |
| **Ampliar foto** (barra superior, Fase 2) | Amplía la foto ×2. Se puede pellizcar y mover. Mientras está ampliada no se desliza entre fotos (para que no choquen los gestos); **Quitar zoom** o Anterior/Siguiente vuelven al modo normal |
| Comando de voz | *"leer mis fotos"*, *"ver fotos"*, *"abre la galería"*, *"leer imagen"*... |

### Decisiones de UX

- **Tiempo de permanencia (dwell):** evita gastar llamadas a la IA mientras el usuario pasa fotos rápido.
- **Caché en memoria:** volver a una foto ya leída la repite **sin coste** y al instante.
- **Sin reintentos automáticos** (regla del proyecto): si falla, se muestra el diálogo accesible de `ErrorHandlerService` con botón *Reintentar*. Una foto fallida no se vuelve a pedir sola.
- **Error de configuración** (falta API key / key inválida): se muestra **una sola vez** y se pausa la lectura automática para no repetir el diálogo en cada foto.
- **Respuesta tardía:** si la IA responde cuando el usuario ya cambió de foto, se guarda en caché pero no se lee (no se mezclan descripciones).
- **Accesibilidad:** botones de 88dp con icono + texto 24sp, `Semantics` en todo, `liveRegion` para estados, respeta "reducir animaciones" del sistema, escala de texto con `FittedBox`.
- **Preguntas (Fase 2):**
  - Al empezar a grabar se detiene la lectura (el micrófono la captaría).
  - Tras soltar se esperan 3 s a la transcripción final (igual que los comandos de voz).
  - Si no se entendió nada: *"No te escuché. Mantén pulsado el botón Preguntar mientras hablas."*, sin llamar a la IA.
  - Cambiar de foto cancela la grabación. Si la respuesta llega tarde, se guarda en el historial de esa foto pero no se lee.
  - El historial vive en memoria y se borra al salir. A la IA solo se envían los últimos 6 turnos.
  - Errores con `ErrorHandlerService`. *Reintentar* reenvía la última pregunta. Permiso de micrófono denegado: diálogo sin *Reintentar*.
- **Zoom como modo (botón), no gesto permanente:** un `InteractiveViewer` siempre activo dentro del `PageView` bloquea el deslizamiento entre fotos. Además, el pellizco es difícil con TalkBack; un botón es más fácil de descubrir.

---

## 2. Proveedor de IA: decisión

### Recomendación para el MVP: **Claude Haiku 5.5 (default, ya configurado)**

| Criterio | Por qué |
|---|---|
| **Coste** | ~0,10 USD por millón de tokens de entrada y 0,50 USD por millón de salida (prompts < 100K). Una foto (~1.500 tokens) + respuesta (~400 tokens) ≈ **0,0004 USD por foto** (≈ 2.500 fotos por 1 USD). Estimación: verifica en la [página de precios de Anthropic](https://www.anthropic.com/pricing), el tokenizer nuevo puede variar las cifras. |
| **Cero configuración** | Reutiliza `Secrets.claudeApiKey`, que ya usa el LLM Parser (Funcionalidad 4.4). No hay que crear cuentas. |
| **Calidad** | Buen OCR en español (informes, análisis, capturas) y descripción de fotos. |
| **Privacidad** | La API de Anthropic no usa los datos de la API para entrenar por defecto (relevante para informes médicos). |

### Alternativas (sin tocar código, vía `--dart-define`)

Un único cliente **compatible con OpenAI** (`/chat/completions` con `image_url`) cubre todas estas opciones:

| Proveedor | Coste aprox. | Notas |
|---|---|---|
| **Ollama (local)** | Gratis | Necesita un ordenador con GPU/CPU potente en la misma red WiFi. Bueno para desarrollo y pruebas sin gastar. **No apto para producción** (el móvil no puede ejecutar el modelo). Modelos con visión: `qwen2.5vl`, `llama3.2-vision`, `gemma3`. Calidad de OCR menor en informes largos. |
| **DeepSeek** | Muy barato | Según fuentes de terceros, desde septiembre de 2026 los modelos Flash aceptan imágenes con formato OpenAI. **Verifica** el nombre exacto del modelo y la disponibilidad en la [documentación oficial de DeepSeek](https://api-docs.deepseek.com/). Servidores en China: valora la privacidad de datos médicos. |
| **OpenAI** | Barato | `gpt-4.1-mini` u otro modelo mini con visión. Requiere cuenta y saldo. |
| **Gemini** | Muy barato / capa gratuita | Endpoint de compatibilidad OpenAI. **Ojo:** en la capa gratuita Google puede usar los datos para mejorar sus productos. No recomendado para informes médicos sin plan de pago. |

> **Por qué no Ollama como default:** "gratis" solo si hay un servidor propio encendido 24/7 al que el móvil pueda llegar. Para un MVP con usuarios reales, Haiku cuesta céntimos al mes y no requiere infraestructura.

---

## 3. Configuración (lo que tienes que hacer)

### Opción A — Claude (default): **no hay que hacer nada**

Si `lib/config/secrets.dart` ya tiene `claudeApiKey` (Funcionalidad 4.4), la función funciona tal cual:

```bash
flutter run
```

Si aún no la tienes:
1. Crea una cuenta en https://console.anthropic.com
2. Añade saldo (con 5 USD hay para miles de fotos)
3. Crea una API key en https://console.anthropic.com/settings/keys
4. Pégala en `lib/config/secrets.dart`:
   ```dart
   static const String claudeApiKey = 'sk-ant-...';
   ```

### Opción B — Otro proveedor (OpenAI, DeepSeek, Gemini, Ollama)

1. Copia el ejemplo (el archivo real está en `.gitignore`):
   ```bash
   cp vision.env.example.json vision.env.json
   ```
2. Edita `vision.env.json`:

   **OpenAI**
   ```json
   {
     "VISION_PROVIDER": "openai_compatible",
     "VISION_BASE_URL": "https://api.openai.com/v1",
     "VISION_MODEL": "gpt-4.1-mini",
     "VISION_API_KEY": "sk-..."
   }
   ```

   **DeepSeek** (verifica el nombre del modelo en su documentación)
   ```json
   {
     "VISION_PROVIDER": "openai_compatible",
     "VISION_BASE_URL": "https://api.deepseek.com/v1",
     "VISION_MODEL": "<modelo-con-vision>",
     "VISION_API_KEY": "sk-..."
   }
   ```

   **Gemini**
   ```json
   {
     "VISION_PROVIDER": "openai_compatible",
     "VISION_BASE_URL": "https://generativelanguage.googleapis.com/v1beta/openai",
     "VISION_MODEL": "<modelo-flash>",
     "VISION_API_KEY": "AIza..."
   }
   ```

   **Ollama local** (sin API key)
   ```json
   {
     "VISION_PROVIDER": "openai_compatible",
     "VISION_BASE_URL": "http://192.168.1.50:11434/v1",
     "VISION_MODEL": "qwen2.5vl"
   }
   ```
3. Ejecuta con:
   ```bash
   flutter run --dart-define-from-file=vision.env.json
   ```

#### Notas para Ollama
- En el ordenador: `ollama pull qwen2.5vl` y arranca con `OLLAMA_HOST=0.0.0.0 ollama serve` para que el móvil pueda conectarse.
- Usa la IP LAN del ordenador (`ipconfig getifaddr en0` en macOS). Desde el **emulador** Android usa `http://10.0.2.2:11434/v1`.
- Android bloquea HTTP sin TLS por defecto. Para pruebas locales hay que permitir tráfico *cleartext* solo hacia esa IP con un `network_security_config.xml` de debug. **No** se ha activado en este PR para no relajar la seguridad de la app.

### Variables disponibles

| Variable | Default | Descripción |
|---|---|---|
| `VISION_PROVIDER` | `anthropic` | `anthropic` u `openai_compatible` |
| `VISION_MODEL` | `claude-haiku-5-5` (anthropic) | Modelo a usar. Obligatorio para `openai_compatible`. |
| `VISION_BASE_URL` | `https://api.openai.com/v1` | Solo `openai_compatible` |
| `VISION_API_KEY` | — | Solo `openai_compatible` (no necesaria para IPs locales) |
| `IMAGE_READER_DWELL_MS` | `2000` | Milisegundos en una foto antes de leerla |

El parser de comandos de voz tiene sus propias variables con el mismo formato: `COMMANDS_LLM_PROVIDER`, `COMMANDS_LLM_MODEL`, `COMMANDS_LLM_BASE_URL` y `COMMANDS_LLM_API_KEY` (ver `lib/services/llm/llm_config.dart`).

Otros parámetros (tamaño de imagen enviado, timeout, tokens de salida, esfuerzo de razonamiento, turnos de historial) están en `lib/config/image_reader_config.dart`.

> **Si cambias `VISION_MODEL` a otro modelo de Claude:** las peticiones envían `output_config.effort = low`. Los modelos actuales lo aceptan, pero algunos antiguos (por ejemplo Claude Haiku 4.5) responden con error. En ese caso, cambia `ImageReaderConfig.effort`.

---

## 4. Arquitectura

```
VoiceCommandScreen ──(botón "Leer mis fotos" / comando de voz)──► ImageReaderScreen
                                                                    │
                                                         ImageReaderProvider (ChangeNotifier, scoped a la pantalla)
                                                         ├─ GalleryService ──► PhotoManagerGalleryService (photo_manager)
                                                         ├─ ImageReaderService (prompt + parseo)
                                                         │    └─ LLMClient ──► LLMClientFactory.create(LLMUse.imageReading)
                                                         │                     ├─ AnthropicLLMClient (default)
                                                         │                     └─ OpenAICompatibleLLMClient
                                                         ├─ ElevenLabsService (STT de las preguntas, compartido por la app)
                                                         └─ TTSService (flutter_tts, ya existente)
```

La capa `lib/services/llm/` es común con el parser de comandos de voz (Funcionalidad 4.4). Ver [ADR-001](./adr/ADR-001-capa-ia-unificada.md).

| Archivo | Responsabilidad |
|---|---|
| `lib/config/image_reader_config.dart` | Configuración no secreta del lector (UX, imagen, tokens, historial) |
| `lib/services/llm/llm_config.dart` | Proveedor y modelo por uso (`VISION_*`, `COMMANDS_LLM_*`) |
| `lib/prompts/image_reader_prompt.dart` | Prompt único para todos los proveedores (tipos de imagen, reglas de lectura y de respuesta a preguntas, formato JSON) |
| `lib/models/image_description.dart` | `ImageKind` + parser robusto de la respuesta (JSON, JSON en ```` ``` ````, o texto plano) |
| `lib/models/image_chat_turn.dart` | Pregunta + respuesta (Fase 2) |
| `lib/services/image_reader_service.dart` | `describeImage` y `askAboutImage` sobre `LLMClient`. Traduce errores genéricos a códigos `VISION_*` |
| `lib/services/llm/*` | Transporte: clientes Claude y OpenAI-compatible, errores HTTP → `AppError`, prompt caching |
| `lib/services/gallery_service.dart` | Permisos + carga paginada + JPEG reescalado (1568px) |
| `lib/providers/image_reader_provider.dart` | Dwell timer, caché, estados, coordinación TTS/STT, preguntas, paginación |
| `lib/screens/image_reader_screen.dart` | UI accesible a pantalla completa, botón Preguntar, modo ampliar |

### Preguntas y prompt caching

Cada pregunta envía: `system` + **[imagen + instrucción]** + descripción inicial + últimos turnos + pregunta nueva. El primer mensaje es idéntico al de la lectura y lleva un punto de caché (`cache_control`). Así, con Claude, la imagen y el prompt de sistema se leen de caché (~10 % del precio de entrada y menos latencia) en las preguntas hechas en los 5 minutos siguientes. Para que el prefijo sea idéntico byte a byte, el provider reutiliza los **mismos bytes JPEG** que envió en la lectura.

Para comprobarlo, los logs de `AnthropicLLMClient` muestran `cacheRead=...` en cada petición: en la primera pregunta sobre una foto ya leída debe ser mayor que 0. Se registran con `developer.log`, así que **no aparecen en la consola de `flutter run` ni en `flutter logs`**: hay que abrir la pestaña *Logging* de DevTools (la URL aparece al ejecutar `flutter run`) y filtrar por `AnthropicLLMClient`.

### Razonamiento del modelo (Claude Haiku 5.5)

Claude Haiku 5.5 razona por defecto, y ese razonamiento cuenta para `max_tokens`. El lector envía `effort: low` y deja margen de tokens (4000 para la lectura, 2000 para las respuestas). Solo se cobran los tokens generados.

**Imagen enviada a la IA:** JPEG ~1568px en el lado mayor, calidad 85. Suficiente para leer texto pequeño de informes y mantiene el coste bajo.

**Permisos Android** (`AndroidManifest.xml`): `READ_MEDIA_IMAGES` (13+), `READ_EXTERNAL_STORAGE` (≤12), `READ_MEDIA_VISUAL_USER_SELECTED` (acceso parcial en 14+, se activa al subir `targetSdk` a 34).

**Errores** (`ErrorCodes`): `VISION_API_KEY_MISSING`, `VISION_REQUEST_FAILED`, `VISION_EMPTY_RESPONSE`, `GALLERY_PERMISSION_DENIED`, `GALLERY_LOAD_FAILED`, `MIC_PERMISSION_DENIED` (Fase 2), con mensajes accesibles en `ErrorMessages`. La capa de IA usa códigos genéricos (`LLM_API_KEY_MISSING`, `LLM_REQUEST_FAILED`, `LLM_TIMEOUT`...) que `ImageReaderService` traduce a los del lector.

---

## 5. Privacidad (importante para Google Play)

- Las fotos **solo** se envían a la IA cuando el usuario se detiene en una foto dentro de esta pantalla o hace una pregunta sobre ella. No hay envío en segundo plano.
- **Fase 2:** la voz de la pregunta se transcribe con ElevenLabs (como los comandos de voz) y el texto de la pregunta se envía a la IA junto con la foto.
- No se guarda nada en disco ni en Firebase: las descripciones, preguntas y respuestas viven en memoria y se borran al salir de la pantalla. La caché de prompts de Anthropic guarda temporalmente la petición en sus servidores (5 minutos) y no se usa para entrenar.
- **Declaración de privacidad actualizada** en `CLAUDE.md` (sección Google Play). El texto anterior (*"NO recopilamos datos. Todo es local"*) dejó de ser exacto. Texto para la ficha de Google Play y la política de privacidad:

  > *"Cuando usas 'Leer mis fotos', la foto que estás viendo y las preguntas que haces sobre ella se envían de forma segura a un servicio de inteligencia artificial (Anthropic) solo para describirla y responderte en voz alta. Tu voz se convierte en texto con ElevenLabs. No guardamos tus fotos, tus preguntas ni las respuestas."*

  ⚠️ Antes de publicar, la política de privacidad pública (URL de la ficha de Google Play) y el formulario de **Seguridad de los datos** de Play Console deben reflejar este texto: fotos y audio compartidos con terceros para la funcionalidad de la app, sin almacenamiento.

- El prompt prohíbe diagnósticos o consejos médicos e identifica a personas reales; siempre recuerda consultar con el médico.

---

## 6. Fase 2: preguntar sobre la foto ✅

Implementada en `feature/8-image-reader-phase-2`, siguiendo el diseño previsto:

1. **UI:** botón *"Preguntar sobre la foto"* (mantener pulsado o tocar/tocar, compatible con TalkBack) sobre los controles.
2. **STT:** `ElevenLabsService` (el mismo de los comandos de voz).
3. **Servicio:** `ImageReaderService.askAboutImage(bytes, description:, history:, question:)`.
4. **Provider:** historial por foto (`Map<String, List<ImageChatTurn>>`) junto a la caché de descripciones.
5. **Coste:** prompt caching de Anthropic sobre la imagen (ver § 4).
6. **Extra:** modo ampliar (zoom).

Antes se hizo la unificación de la capa de IA ([ADR-001](./adr/ADR-001-capa-ia-unificada.md)), que también actualizó el modelo del parser de voz (`claude-3-haiku-20240307`, retirado el 20 de abril de 2026).

**Evolución:** leer cualquier pantalla del móvil, no solo la galería, con un disparador desde otras apps. Ver la spec en el BACKLOG (Funcionalidad 6.5).

Otras mejoras candidatas: filtrar solo capturas de pantalla (álbum *Screenshots*), compartir la descripción por WhatsApp con un familiar, extraer un "pipeline de lectura" reutilizable para la 6.5.

---

## 7. Tests

| Test | Cubre |
|---|---|
| `test/models/image_description_test.dart` | Parseo JSON / fences / texto plano / limpieza markdown |
| `test/services/llm/anthropic_llm_client_test.dart` | Request (base64, modelo, system, `cache_control`, `effort`), bloques `thinking` ignorados, uso de caché, errores 401/429/500/timeout, key ausente |
| `test/services/llm/openai_compatible_llm_client_test.dart` | URL, Bearer, data URL, turnos de texto como string, uso cacheado, Ollama sin key, errores |
| `test/services/image_reader_service_test.dart` | Petición de lectura, prefijo de caché idéntico en preguntas, historial limitado, traducción de errores a `VISION_*` |
| `test/services/llm_parser_service_test.dart` | Parser de voz sobre `LLMClient`: parseo, caché, `null` ante errores |
| `test/providers/image_reader_provider_test.dart` | Permisos, dwell, cancelación al deslizar, caché, respuesta tardía, sin reintentos automáticos, pausa por error de configuración, paginación, dispose. **Fase 2:** grabación, transcripción, mismos bytes para la caché, historial, transcripción vacía, micrófono denegado, soltar durante el permiso, cambio de foto, respuesta tardía, reintentar pregunta |
| `test/screens/image_reader_screen_test.dart` | Render, botones ≥80dp, lectura tras dwell, navegación, ocultar texto, permiso denegado. **Fase 2:** botón Preguntar (toque, mantener pulsado, doble toque de TalkBack), conversación en el panel, modo ampliar |
| `test/utils/nlp_parser_test.dart` | Comando de voz `openImageReader` |

Casos manuales con TalkBack: [`manual-test-cases/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md`](./manual-test-cases/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md)
