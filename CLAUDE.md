# App de Accesibilidad para Adultos Mayores

## Información del Proyecto

**Propósito:** App Flutter para adultos mayores (60+) con baja visión
**Usuarios:** Personas con experiencia técnica limitada que usan TalkBack/VoiceOver
**Plazo:** 3 meses
**Plataformas:** Android (prioridad), iOS v2.0 (funcionalidad limitada)

### Estado Actual del Proyecto

**Versión:** 1.0.0 - Setup inicial completado ✅

El proyecto está en su fase inicial con la infraestructura base configurada y lista para el desarrollo de funcionalidades del MVP. La app compila correctamente, Firebase está integrado, y el tema accesible cumple con estándares WCAG 2.1 AA.

**Historial de cambios:** Ver [CHANGELOG.md](./CHANGELOG.md) para detalles de implementación.
**Próximas funcionalidades:** Ver [BACKLOG.md](./.claude/docs/BACKLOG.md)

### Funcionalidades Core
1. Control remoto de pantalla (soporte familiar vía WebRTC)
2. Comandos de voz para automatización de WhatsApp
3. Interfaz con botones grandes y alto contraste
4. Leer mensajes de WhatsApp en voz alta

---

## Stack Tecnológico

### Frontend
- **Flutter:** 3.19+
- **Dart:** 3.0+
- **State Management:** Provider

### Servicios de Voz
- **STT (Speech-to-Text):** ElevenLabs Scribe v2 WebSocket (ultra-baja latencia 150ms, alta precisión)
- **TTS (Text-to-Speech):** flutter_tts (motor nativo Android/iOS, gratis, offline, latencia 50-200ms)

### Otros Servicios
- **Control Remoto:** WebRTC custom + Firebase Firestore (signaling)
- **Base de datos local:** Hive

### Código Nativo
- **Android:** Kotlin (AccessibilityService, WhatsApp automation)
- **iOS:** Swift (ReplayKit screen sharing - v2.0)

### Dependencias Flutter
```yaml
# State Management
provider: ^6.1.1

# Firebase
firebase_core: ^2.24.2
cloud_firestore: ^4.13.6
firebase_messaging: ^14.7.9

# Features
flutter_webrtc: ^0.9.48
flutter_accessibility_service: ^1.0.0  # Nota: v3.0.0 no existe en pub.dev
permission_handler: ^11.1.0

# Networking
http: ^1.1.0
dio: ^5.4.0
web_socket_channel: ^2.4.0

# Text-to-Speech (TTS)
flutter_tts: ^0.0.45  # Motor nativo Android/iOS

# Storage
hive: ^2.2.3
hive_flutter: ^1.1.0
```

---

## Estructura del Proyecto

**Nota:** Esta estructura incluye archivos implementados (✅) y plantillas futuras (🔜).

```
lib/
├── main.dart                             ✅ Implementado
├── config/
│   ├── app_colors.dart                   ✅ PALETA ÚNICA (menú, botón de voz, temas)
│   ├── menu_layout.dart                  ✅ Espaciados únicos del menú numerado
│   ├── secrets.dart                      ✅ Implementado (gitignored)
│   └── secrets.example.dart              ✅ Implementado
├── errors/                               ✅ GESTIÓN CENTRALIZADA DE ERRORES
│   ├── app_error.dart                    ✅ Modelo base unificado
│   ├── error_category.dart               ✅ Enums de categorías
│   └── error_codes.dart                  ✅ Códigos de error normalizados
├── screens/
│   ├── home_screen.dart                  ✅ Menú principal numerado + voz (Feature 3.1)
│   ├── menu_category_screen.dart         ✅ Submenús numerados (Feature 3.1)
│   ├── image_reader_screen.dart          ✅ Lector de fotos (Feature 6.4)
│   ├── guided_camera_screen.dart         ✅ Cámara guiada con avisos de voz, reutilizable (Feature 13.0)
│   ├── health_reader_screen.dart         ✅ Salud: leer informes, recetas y medicinas (Feature 13.1/13.2)
│   ├── whatsapp_screen.dart              ✅ Mis contactos: recientes de WhatsApp (Feature 5)
│   ├── contact_search_screen.dart        ✅ Buscar en la agenda del teléfono (Feature 5)
│   ├── phone_status_screen.dart          ✅ Estado del teléfono: permisos para quien ayuda (Feature 7)
│   └── remote_control_screen.dart        🔜 Próxima funcionalidad
├── services/
│   ├── elevenlabs_service.dart           ✅ STT (Speech-to-Text)
│   ├── on_device_speech_service.dart     ✅ STT del teléfono (respaldo sin internet)
│   ├── connectivity_service.dart         ✅ ¿Hay internet de verdad? (botón de voz naranja)
│   ├── voice_command_log.dart            ✅ Registro de peticiones de voz (local + Firestore opcional)
│   ├── app_search_service.dart           ✅ Abre la búsqueda en otra app (YouTube) con un enlace
│   ├── mobile_data_service.dart          ✅ Reiniciar datos móviles (accesibilidad pulsa el icono del panel rápido)
│   ├── whatsapp_unread_service.dart      ✅ Chats de WhatsApp sin leer (accesibilidad lee la lista filtrada, 14)
│   ├── app_update_service.dart           ✅ Buscar e instalar versiones nuevas (Firebase App Distribution + accesibilidad)
│   ├── gallery_service.dart              ✅ Galería de fotos (photo_manager)
│   ├── llm/                              ✅ CAPA DE IA UNIFICADA (ADR-001)
│   │   ├── llm_client.dart               ✅ Interfaz abstracta (transporte)
│   │   ├── llm_request.dart / llm_response.dart ✅ Texto + imágenes, caché, uso
│   │   ├── llm_config.dart               ✅ Proveedor + modelo POR USO
│   │   ├── llm_client_factory.dart       ✅ Factory según config
│   │   ├── llm_errors.dart               ✅ HTTP / timeout / red → AppError
│   │   └── implementations/              ✅ Gemini (default, vía endpoint OpenAI-compatible) + Anthropic + OpenAI-compatible
│   ├── image_reader_service.dart         ✅ Lector de fotos: describir + preguntas (6.4)
│   ├── health_reader_service.dart        ✅ Salud: leer con IA diciendo si se lee con seguridad (13)
│   ├── health_photo_store.dart           ✅ Salud: guardar fotos en álbumes Lamb Informes/Recetas/Medicinas (13.3)
│   ├── spoken_question_recorder.dart     ✅ Grabar una pregunta por voz (Salud)
│   ├── camera/                           ✅ Cámara guiada: luz/nitidez/movimiento, encuadre, cuándo hablar, preparar la foto
│   ├── ocr/                              ✅ Reconocimiento de texto en el teléfono (ML Kit): Salud sin internet
│   ├── llm_parser_service.dart           ✅ Parser de comandos de voz con IA (4.4)
│   ├── tts/                              ✅ ABSTRACCIÓN ESCALABLE DE TTS
│   │   ├── tts_service.dart              ✅ Interfaz abstracta
│   │   ├── tts_config.dart               ✅ Configuración global
│   │   ├── tts_factory.dart              ✅ Factory singleton
│   │   └── implementations/
│   │       └── flutter_tts_service.dart  ✅ Implementación activa (nativa)
│   ├── firebase_signaling_service.dart   ✅ Firebase Signaling
│   ├── webrtc_client_service.dart        ✅ WebRTC Client
│   ├── webrtc_service.dart               ✅ WebRTC Base
│   ├── foreground_service.dart           ✅ Servicio en primer plano
│   ├── error_handler_service.dart        ✅ PUNTO CENTRAL DE ERRORES
│   ├── logger_service.dart               ✅ Logging en memoria
│   ├── ERROR_HANDLER_GUIDE.dart          ✅ Guía de uso (ejemplos)
│   ├── whatsapp_service.dart             🔜 Platform Channel → Kotlin
│   └── preferences_service.dart          🔜 Preferencias
├── providers/
│   ├── phone_status_provider.dart        ✅ Permisos al arrancar + estado del teléfono (Feature 7)
│   ├── remote_control_provider.dart      ✅ State management control remoto
│   ├── remote_viewer_provider.dart       ✅ State management viewer
│   ├── image_reader_provider.dart        ✅ Lector de fotos (dwell + caché + preguntas)
│   ├── voice_command_provider.dart       🔜 State management comandos
│   └── whatsapp_provider.dart            🔜 State management WhatsApp
├── models/
│   ├── home_menu.dart                    ✅ FUENTE ÚNICA del menú numerado (3.1)
│   ├── remote_session.dart               ✅ Modelo de sesiones remotas
│   ├── webrtc_signaling_message.dart     ✅ Mensajes WebRTC
│   ├── command.dart                      🔜 Modelo de comandos
│   └── whatsapp_action.dart              🔜 Modelo de acciones WhatsApp
├── utils/
│   ├── error_messages.dart               ✅ Mensajes accesibles para usuario
│   ├── nlp_parser.dart                   🔜 Parser de lenguaje natural
│   └── constants.dart                    🔜 Constantes globales
└── widgets/                              ✅ WIDGETS REUTILIZABLES
    ├── accessible_button.dart            ✅ Botón accesible (80dp, Semantics)
    ├── base_screen_layout.dart           ✅ Layout base con footer sticky
    ├── connection_status_indicator.dart  ✅ Indicador de estado WebRTC
    └── session_code_display.dart         ✅ Display de código de sesión

android/app/src/main/kotlin/
├── MainActivity.kt                       ✅ Implementado (básico)
├── AssistantAccessibilityService.kt      🔜 Servicio de accesibilidad
├── WhatsAppAutomation.kt                 🔜 Automatización WhatsApp
└── NotificationListener.kt               🔜 Listener de notificaciones
```

---

## Documentación del Proyecto

### Archivos de Referencia

- **[CLAUDE.md](./CLAUDE.md)** (este archivo) - Guía de referencia técnica del proyecto
- **[README.md](./README.md)** - Guía de desarrollo y setup
  - Setup inicial completo
  - Ejecución en emulador Android
  - Gestión de procesos Flutter
  - Troubleshooting común
- **[CHANGELOG.md](./CHANGELOG.md)** - Historial de cambios del proyecto
- **[ARQUITECTURA_APP_ACCESIBILIDAD.md](./ARQUITECTURA_APP_ACCESIBILIDAD.md)** - Análisis técnico de decisiones de arquitectura

### Documentación Interna (.claude/docs/)

- **BACKLOG.md** - Tareas pendientes del proyecto
- **ROADMAP.md** - Hoja de ruta del desarrollo
- **DISTRIBUCION.md** - Publicar versiones (Firebase App Distribution), experiencia de instalación y pendientes de actualización
- **REGISTRO_COMANDOS_VOZ.md** - Registro de peticiones de voz (qué se guarda, reglas de Firestore, cómo analizarlo)
- **FUNCIONALIDAD_6.4_LECTOR_FOTOS.md** - Lector de fotos con IA: setup de proveedores, costes y privacidad
- **FUNCIONALIDAD_13_SALUD.md** - Salud: cámara guiada (umbrales y cómo afinarlos), regla de oro y lectura con IA
- **adr/** - Decisiones de arquitectura (ADR-001: unificar la capa de IA)
- **SETUP_COMPLETADO.md** - Confirmación de setup inicial (gitignored, solo local)

### Reglas de Desarrollo (.claude/rules/)

- **accessibility.md** - Reglas de accesibilidad (WCAG 2.1 AA)
- **platform-channels.md** - Guía de Platform Channels Flutter ↔ Kotlin
- **whatsapp-automation.md** - Reglas para automatización WhatsApp

### Skills de Claude Code (.claude/skills/)

- **accessibility/** - Guía de TalkBack y diseño inclusivo
- **platform-channels/** - Guía de implementación de platform channels
- **debugging/** - Debugging específico de Flutter/Android
- **development/** - Workflow de desarrollo general

---

## Widgets Reutilizables

### Menú numerado (pantalla principal y submenús)

La home es un menú tipo centralita ("toca 1 y luego 3"). **Se define en
`lib/models/home_menu.dart`**: añadir una opción es añadir una entrada allí
(botón, número, lectura en voz, tutorial y "comandos de…" se actualizan solos).
Ver `.claude/docs/FUNCIONALIDAD_3.1_MENU_PRINCIPAL.md`.

- `MenuScaffold` - lista + respuesta visible + botón de voz fijo + errores de comandos
- **Colores: solo en `lib/config/app_colors.dart`. Espaciados: solo en `lib/config/menu_layout.dart`.** No poner `Color(0x...)` ni `Colors.*` sueltos en el menú (el test de contraste comprueba `AppColors.contrastPairs`)
- `NumberedMenuButton` - botón con número grande, color (≥ 4.5:1), subtítulo y pulsación larga opcionales, "Opción N, X" para TalkBack. También lo usan las listas de contactos (`AppColors.contactColors`)
- `NumberedMenuActionRow` - varias acciones bajo un número (ej. Bajar / Subir volumen)
- `VoiceCommandButton` - "Mantén presionado para hablar"
- Los botones llaman a `VoiceCommandProvider.runCommand(CommandType)`: misma lógica que la voz
- Vibración: `AppHaptics.tap()` / `AppHaptics.strong()` (paquete `haptic_feedback`, funciona en Samsung)


### BaseScreenLayout - Layout Base para Pantallas

Widget estándar para crear pantallas consistentes en toda la app. Proporciona:
- Contenido scrollable automáticamente
- Footer sticky con botones principales
- Semántica completa para TalkBack

**Uso:**
```dart
BaseScreenLayout(
  title: 'Título de Pantalla',
  showBackButton: true,              // Mostrar botón ← (default: true)
  content: [
    // Lista de widgets scrollables
    ConnectionStatusIndicator(...),
    SessionCodeDisplay(...),
  ],
  footerActions: [
    // 1-3 botones sticky en el footer
    AccessibleButton(
      label: 'Acción Principal',
      onPressed: () => ...,
    ),
  ],
)
```

**Características:**
- Contenido automáticamente scrollable (SingleChildScrollView)
- Footer sticky usando `persistentFooterButtons` de Scaffold
- Semántica con `container: true` en el footer
- Espaciado consistente: 24dp en contenido, 16dp entre botones
- Si `footerActions` está vacío, no muestra footer

**Parámetros opcionales:**
- `appBarActions`: Widgets para el trailing del AppBar
- `floatingActionButton`: FAB opcional

---

## Convenciones de Código

### Dart/Flutter
| Elemento | Convención | Ejemplo |
|----------|------------|---------|
| Classes | PascalCase | `ElevenLabsService` |
| Variables/funciones | camelCase | `startListening()` |
| Constantes | lowerCamelCase | `apiKey` |
| Archivos | snake_case | `elevenlabs_service.dart` |

**Reglas:**
- Indentación: 2 espacios
- Async: usar `async/await` (evitar `.then()`)
- State management: Provider

### Kotlin
| Elemento | Convención | Ejemplo |
|----------|------------|---------|
| Classes | PascalCase | `MainActivity` |
| Funciones/variables | camelCase | `openChat()` |
| Constantes | UPPER_SNAKE_CASE | `WHATSAPP_PACKAGE` |

**Reglas:**
- Indentación: 4 espacios
- Null safety: usar `?` y `!!` correctamente

### Accesibilidad (Obligatorio)
- ✅ `Semantics` en TODOS los widgets interactivos
- ✅ Botones: mínimo **80dp altura**
- ✅ Texto: mínimo **24sp**
- ✅ Testar con TalkBack antes de commit

### Optimización de Tokens (Eficiencia)

**Usuario ejecuta manualmente:**
- `flutter analyze` - Usuario reporta errores específicos
- `flutter test` - Usuario ejecuta y reporta resultados
- `flutter run` - Usuario ejecuta la app
- `flutter logs` - Usuario filtra y comparte logs relevantes

**Claude solo ejecuta:**
- Comandos git (status, diff, commit, etc.)
- Ediciones de archivos (Write, Edit, Read cuando necesario)

**Minimizar lecturas:**
- Confiar en contexto de mensajes anteriores (no releer archivos)
- Leer solo secciones necesarias con offset/limit
- Usar Grep para búsquedas específicas vs Read de archivo completo
- Usuario provee errores/logs exactos en lugar de ejecutar comandos

**Ver:** `.claude/rules/token-optimization.md` para detalles completos

---

## 🚨 Gestión Centralizada de Errores (NUEVO)

### Arquitectura

La app usa un **servicio central único** (`ErrorHandlerService`) para manejar TODOS los errores. Esto garantiza:

✅ **Consistencia:** Mismo flujo para todos los errores
✅ **Accesibilidad:** Diálogos modales + TTS obligatorio
✅ **Debugging:** Logging centralizado + códigos normalizados
✅ **Sin confusión:** Sin reintentos automáticos

### Archivos Relacionados

- **`lib/errors/app_error.dart`** - Modelo base unificado para todos los errores
- **`lib/errors/error_category.dart`** - Categorías: PlatformChannel, Firebase, ElevenLabs, WebRTC, Network
- **`lib/errors/error_codes.dart`** - Códigos normalizados por categoría
- **`lib/services/error_handler_service.dart`** - ⭐️ **PUNTO CENTRAL** - Usa SIEMPRE este servicio
- **`lib/services/logger_service.dart`** - Logging en memoria (máximo 100 logs)
- **`lib/utils/error_messages.dart`** - Mensajes accesibles en español para usuario + TTS
- **`lib/services/ERROR_HANDLER_GUIDE.dart`** - Ejemplos y mejores prácticas

### Uso Simple

**IMPORTANTE:** ErrorHandlerService obtiene TTS automáticamente usando `TTSFactory.getInstance()`. **NO pasar `ttsService` como parámetro.**

```dart
// EN CUALQUIER SERVICE, PROVIDER O SCREEN:
try {
  await miServicio.hacerAlgo();
} catch (e) {
  if (context.mounted) {
    await ErrorHandlerService.handleError(
      context: context,
      error: e,
      service: 'MiService',
      canRetry: true,  // Opcional: mostrar botón "Reintentar"
      onRetry: () => miServicio.hacerAlgo(),  // Opcional: callback
    );
  }
}
```

### Características Automáticas

1. **Normaliza cualquier error:**
   - `AppError` → se usa directamente
   - `PlatformException` → convierte a AppError
   - `FirebaseException` → categoriza como firebase
   - `SocketException` → detecta como error de red
   - Otros → marca como unknown

2. **Genera mensaje accesible:**
   - Automáticamente en español
   - Lenguaje simple (para personas 60+)
   - Optimizado para TTS

3. **Reproduce con TTS:**
   - Si `ttsService` disponible, reproduce el mensaje
   - Si TTS falla, continúa sin romper

4. **Muestra diálogo modal:**
   - Modal (visible para baja visión)
   - Botones 80dp + texto 24sp
   - Semantics para TalkBack
   - Siempre: botón "Cerrar"
   - Condicionalmente: botón "Reintentar"

5. **Registra logs:**
   - Todos los errores en memoria
   - Máximo 100 logs (FIFO)
   - Timestamps + tags + stack traces

### Categorías de Errores (en orden de criticidad)

```
1. PLATFORM_CHANNEL   → Errores de Kotlin/Android
2. FIREBASE           → Firestore, Authentication
3. ELEVENLABS         → STT/TTS API
4. WEBRTC             → Control remoto
5. NETWORK            → Internet connectivity
6. UNKNOWN            → No clasificado
```

### Cuándo Usar `canRetry`

**`canRetry=true`** (mostrar botón "Reintentar"):
- Error transitorio (sin internet, timeout)
- Reintentar tiene sentido
- No es configuración faltante

**`canRetry=false`** (solo botón "Cerrar"):
- Error permanente (permiso denegado)
- Necesita acción manual (Configuración)
- Reintentar sin cambios no ayuda

### Mejores Prácticas

✅ **HACER:**
- Pasar `ttsService: context.read<ElevenLabsService>()`
- Ofrecer `onRetry` solo si tiene sentido
- Usar nombres de service descriptivos
- Capturar errors en try-catch

❌ **NO HACER:**
- Mostrar diálogos de error manuales (usa ErrorHandlerService)
- Reintentos automáticos
- Mensajes técnicos al usuario
- Ignorar errores en Platform Channel

---

## Comandos Frecuentes

```bash
# Desarrollo
flutter run                              # Ejecutar app
flutter run --analyze-accessibility      # Con análisis accesibilidad
flutter logs                             # Ver logs

# Testing
flutter test                             # Unit tests
flutter analyze                          # Análisis estático

# Build
flutter build apk --release              # APK release
flutter build appbundle --release        # App Bundle (Google Play)

# Firebase
flutterfire configure                    # Configurar proyecto

# Git (antes de commit)
flutter analyze && flutter test
```

---

## Secrets y Variables de Entorno

**Archivo:** `lib/config/secrets.dart` (gitignored)

```dart
class Secrets {
  static const String elevenLabsApiKey = 'sk-...';
  static const String elevenLabsVoiceId = 'voice_id_here';
}
```

**Crear desde template:**
```bash
cp lib/config/secrets.example.dart lib/config/secrets.dart
# Editar con API keys reales
```

**NUNCA commitear:**
- `lib/config/secrets.dart`
- `android/app/google-services.json`
- `*.keystore`, `.env`

---

## Limitaciones de Plataforma

### Android (Prioridad 1)
- ✅ Control remoto completo
- ✅ Automatización WhatsApp
- ⚠️ Frágil ante actualizaciones de WhatsApp
- ⚠️ Xiaomi/Huawei requieren pasos extra para Accessibility

### iOS (v2.0)
- ✅ UI simplificada + comandos de voz
- ⚠️ Screen sharing solo lectura
- ❌ NO control remoto
- ❌ NO automatización WhatsApp

---

## RustDesk como Referencia

**Propósito:** Estudiar arquitectura WebRTC + AccessibilityService (NO fork)

```bash
git clone https://github.com/rustdesk/rustdesk.git
```

**Archivos para estudiar:**
- `flutter/lib/models/native_model.dart` - Platform channels Flutter↔Rust
- `android/app/src/main/kotlin/MainActivity.kt` - Platform channels
- `android/app/src/main/AndroidManifest.xml` - Permisos Accessibility

**Regla:** NO copiar código, solo entender patrones

---

## Estrategia de Voz: STT vs TTS

### STT (Speech-to-Text) - ElevenLabs Scribe v2
ElevenLabs sigue siendo la solución principal para STT:
- Ultra-baja latencia: 150ms
- Alta precisión para adultos mayores
- Soporte 90+ idiomas (incluido español)
- WebSocket para streaming realtime

```dart
final channel = WebSocketChannel.connect(
  Uri.parse('wss://api.elevenlabs.io/v1/speech-to-text/realtime?api_key=$apiKey'),
);
```

### TTS (Text-to-Speech) - flutter_tts (Motor Nativo)

**Cambio:** Migrado de ElevenLabs TTS a flutter_tts (motor nativo).

#### Implementación: flutter_tts
- **Motor:** Android TTS nativo / iOS VoiceOver
- **Costo:** Gratis
- **Latencia:** 50-200ms (muy rápido)
- **Ventajas:** Offline, confiable, accesible, sin costos de API
- **Desventaja:** Voz menos natural que ElevenLabs

```dart
// Usar desde cualquier lado via TTSFactory
final ttsService = TTSFactory.getInstance();
await ttsService.speak('Hola mundo');
```

#### Configuración (Global)
```dart
// lib/services/tts/tts_config.dart
class TTSConfig {
  static const String language = 'es-ES';
  static const double pitch = 1.0;
  static const double speed = 0.4;  // 0.5 = normal en Android e iOS; 1.0 = doble/máximo
  static const double volume = 1.0;
}
```

**Ventajas de usar flutter_tts:**
- ✅ Sin dependencia de APIs externas
- ✅ Funciona offline
- ✅ Sin costos adicionales
- ✅ Accesible y confiable para usuarios con baja visión

---

## Prioridades de Desarrollo

1. **Accesibilidad primero** - TalkBack en cada feature
2. **Errores robustos** - Usuarios no técnicos
3. **Performance** - Dispositivos Android 7.0+ gama baja
4. **Testing real** - Dispositivo físico con TalkBack

### Checklist Pre-Commit
- [ ] `flutter analyze` pasa
- [ ] `flutter test` pasa
- [ ] Testeado con TalkBack activado
- [ ] `Semantics` en widgets interactivos nuevos
- [ ] Logs agregados en código Platform Channel

---

## Google Play - AccessibilityService

**Declaración obligatoria:**
```
Esta app ayuda a adultos mayores con baja visión a usar WhatsApp
mediante comandos de voz.

Permisos:
- Accesibilidad: Toques, deslizamientos, pulsaciones largas y los botones
  Atrás, Inicio, Recientes y Notificaciones, el volumen y el texto que escribe
  el familiar en un campo del teléfono (no se guarda) durante la ayuda a
  distancia, y aceptar
  por el usuario el aviso "Compartir pantalla" (solo unos segundos después
  de que lo pida, y solo el aviso de esta app) y reiniciar los datos
  móviles cuando el usuario lo pide (pulsa su icono en el panel rápido)
- Notificaciones: Leer mensajes en voz alta
- Micrófono: Comandos de voz y preguntas sobre las fotos
- Fotos: Leer en voz alta las fotos que el usuario elige
- Cámara: Hacer fotos a informes, recetas y medicinas para leerlas en voz alta
- Contactos: Abrir el chat de WhatsApp de la persona que el usuario elige
- Actualizar la app: cuando el usuario lo pide, la app busca una versión
  nueva en Firebase App Distribution (con la cuenta de Google del tester) y,
  si la hay, la descarga e instala; el servicio de accesibilidad pulsa los
  cuadros de confirmación de Android durante unos minutos después de pedirlo.
- Buscar en YouTube: la app abre YouTube con la búsqueda que el usuario dicta.
  Lo que se busca se envía a YouTube/Google al abrirse; lamb no lo guarda.
- Registro de uso: la app anota en el propio teléfono lo que se pide por voz
  y si funcionó, para mejorarla. Solo si quien ayuda lo activa, ese registro
  (que incluye lo que se dijo, por ejemplo nombres de contactos) se envía a
  los desarrolladores durante las pruebas, con un identificador aleatorio que
  no identifica a nadie. Se puede apagar en cualquier momento.
- Estadísticas de uso: solo si quien ayuda lo activa (mismo interruptor del
  registro de uso), la app envía a Google (Firebase Analytics y Crashlytics)
  qué pantallas y botones se usan, los errores que salen, qué permisos tiene
  el teléfono, cuántas veces se usa la IA (solo el número de tokens) y si la app
  se cierra sola. Sin identificador de publicidad y
  sin mensajes, contactos, fotos ni lo que se lee o se dice.
- Asistente digital (opcional): si el usuario elige lamb como asistente del
  teléfono, al mantener pulsado el botón de encendido la app se abre y escucha
  lo que se le pide. Nunca escucha por su cuenta: solo cuando se invoca.
- Chats sin leer: cuando el usuario lo pide, la app abre WhatsApp, pulsa el
  filtro "No leídos" y lee de cada chat solo el nombre, la hora y el número de
  mensajes para decirlos en voz alta. No lee el texto de los mensajes y no
  guarda ni envía nada.

Salvo el registro de uso descrito arriba, no guardamos tus datos. Para algunas funciones se envía información
a servicios externos solo en el momento de usarlas:
- Tu voz (comandos y preguntas) se transcribe con ElevenLabs.
- En "Leer mis fotos", la foto que estás viendo y tus preguntas
  sobre ella se envían a un servicio de IA (Google Gemini) para
  describirla. No guardamos tus fotos, preguntas ni respuestas.
- En "Salud", la foto que haces con la cámara (informe, receta o
  medicina) y tus preguntas se envían a un servicio de IA (Google Gemini)
  para leerla. Son datos de salud: no se guardan en el teléfono ni en
  ningún servidor nuestro. Sin internet, el texto se reconoce en el
  propio teléfono y no sale de él. Solo si el usuario toca "Guardar"
  (y lo acepta la primera vez), la foto se guarda en la galería del
  teléfono, en un álbum de Lamb; si hay copia en la nube (Google Fotos),
  también se sube allí. La app solo lee lo que pone; no da consejos
  médicos.
- En "Mis contactos" la aplicación lee la agenda del teléfono para
  buscar el número y abrir el chat. Los contactos NO salen del
  teléfono; solo se guardan, en el propio dispositivo, los últimos
  chats que abriste desde la aplicación.
```

> La declaración anterior ("NO recopilamos datos. Todo es local.") dejó de
> ser exacta con el lector de fotos. Ver
> `.claude/docs/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md` § Privacidad.

**Incluir:**
- Video demo de uso legítimo
- Política de privacidad detallada

---

## Documentación

### APIs Oficiales
- [Flutter Accessibility](https://docs.flutter.dev/ui/accessibility-and-internationalization/accessibility)
- [Platform Channels](https://docs.flutter.dev/platform-integration/platform-channels)
- [Android AccessibilityService](https://developer.android.com/guide/topics/ui/accessibility/service)
- [ElevenLabs STT API](https://elevenlabs.io/docs/capabilities/speech-to-text)

### Packages
- [flutter_accessibility_service](https://pub.dev/packages/flutter_accessibility_service)
- [flutter_webrtc](https://pub.dev/packages/flutter_webrtc)
- [provider](https://pub.dev/packages/provider)

### Políticas
- [Google Play Accessibility Policy](https://support.google.com/googleplay/android-developer/answer/10964491)

---

**Versión:** 1.0.0
**Última actualización:** 27 dic 2025
**Stack:** Flutter + Firebase + WebRTC + ElevenLabs
