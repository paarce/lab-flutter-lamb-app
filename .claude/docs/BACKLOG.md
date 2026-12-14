# BACKLOG - App de Accesibilidad para Adultos Mayores

**Fecha de creación:** 24 dic 2025
**Última actualización:** 12 dic 2026
**Versión:** 2.2
**Sprint objetivo:** MVP (Semanas 1-6)

---

## NUEVAS FUNCIONALIDADES DEFINIDAS (12-13 dic 2026)

Pensadas para el uso diario del adulto mayor. Cada una tiene su sección más abajo, con decisiones ya tomadas
y preguntas abiertas.

| # | Funcionalidad | Esfuerzo | Depende de | Riesgo principal |
|---|---|---|---|---|
| 16 | "Ponme al día" (hora, fecha, chats de WhatsApp sin leer) | Bajo (v1) / medio | 14 para el paso de WhatsApp | Conflicto del parser con "buenos días" y con la palabra "hora" |
| 15 | Buscar en YouTube por voz (diseñado para más apps) | Bajo | Verificar el enlace de búsqueda en el teléfono | Enlace no documentado por YouTube |
| 14 | Chats de WhatsApp sin leer (accesibilidad, 5 primeros) | Medio | Servicio de accesibilidad (ya existe) | Depende de la pantalla de WhatsApp (frágil) |
| 13 | Salud: cámara guiada, informes y recetas, medicinas, guardar en galería | Alto | Cámara nueva, OCR en el teléfono, privacidad | Seguridad del paciente (lecturas erróneas) y datos de salud |

**Orden de implementación sugerido** (de menos a más riesgo; lo decide el usuario): 16 v1 (hora y fecha) → 15 →
14 → 16 completa → 13 (la mayor, por partes: 13.0 cámara, 13.1, 13.2, 13.3, 13.5; 13.4 mucho más adelante).

Menú, según lo decidido: **Asistencia** gana "Ponme al día" (1 → 1) y "Buscar en YouTube" (al final); **WhatsApp**
gana "Mensajes sin leer"; nueva categoría **Salud** (la 5.ª).

---

## ESPECIFICACIÓN DE FUNCIONALIDADES MVP

### FUNCIONALIDAD 1: Setup del Proyecto Flutter

#### Historia de Usuario
```
Como desarrollador del proyecto
Quiero tener una estructura base de Flutter correctamente configurada con todas las dependencias necesarias
Para poder desarrollar las funcionalidades del MVP de forma eficiente y mantenible
```

#### Criterios de Aceptación Funcional
- [ ] El proyecto Flutter compila sin errores en Android 7.0+
- [ ] La estructura de carpetas sigue la convención definida en CLAUDE.md
- [ ] Firebase está configurado y conectado correctamente (Firestore + FCM)
- [ ] Todas las dependencias base están instaladas y funcionando
- [ ] La app puede ejecutarse en emulador y dispositivo físico
- [ ] El estado de la aplicación se gestiona correctamente con Provider

#### Criterios de Aceptación Técnico
- [ ] Flutter SDK versión 3.19 o superior instalado
- [ ] Dart versión 3.0 o superior
- [ ] minSdkVersion = 24 (Android 7.0) en build.gradle
- [ ] targetSdkVersion = 34 (Android 14)
- [ ] Dependencias instaladas según pubspec.yaml:
  - provider: ^6.1.1
  - flutter_webrtc: ^0.9.48
  - flutter_accessibility_service: ^3.0.0
  - http: ^1.1.0
  - dio: ^5.4.0
  - web_socket_channel: ^2.4.0
  - hive: ^2.2.3
  - permission_handler: ^11.1.0
- [ ] Firebase configurado con google-services.json (gitignored)
- [ ] Archivo secrets.dart creado desde secrets.example.dart (gitignored)
- [ ] .gitignore actualizado para proteger secrets y credenciales
- [ ] Hot reload funciona correctamente

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si Firebase no está configurado correctamente?
  - Mostrar error claro indicando configuración faltante
  - Proveer link a documentación de Firebase setup
- ¿Qué pasa si las dependencias tienen conflictos de versión?
  - Documentar versiones exactas que funcionan
  - Usar dependency_overrides si es necesario
- ¿Qué pasa si el dispositivo tiene Android <7.0?
  - Mostrar mensaje claro: "Requiere Android 7.0 o superior"
  - No permitir instalación en Play Store para versiones antiguas

#### Dependencias Técnicas
- **Permisos requeridos:** Ninguno (solo setup base)
- **APIs/SDKs necesarios:**
  - Flutter SDK 3.19+
  - Android SDK API 24+
  - Firebase SDK (Firestore, FCM)
- **Servicios de terceros:**
  - Firebase (cuenta configurada)
  - Cuenta Google para Firebase Console

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [x] En pruebas
- [ ] Listo

---

### FUNCIONALIDAD 2: WebRTC + Firebase para Control Remoto

#### Historia de Usuario
```
Como familiar de una persona con baja visión
Quiero conectarme remotamente al dispositivo de mi familiar usando un código simple de sesión
Para poder ver su pantalla y ayudarle a resolver problemas sin estar físicamente presente
```

#### Criterios de Aceptación Funcional
- [ ] El usuario (adulto mayor) puede generar un código de sesión de 4-6 dígitos desde la app
- [ ] El familiar puede ingresar el código desde su dispositivo y conectarse en <30 segundos
- [ ] La pantalla del adulto mayor se transmite en tiempo real con latencia <2 segundos en WiFi
- [ ] El familiar puede tocar elementos en la pantalla y estos toques se ejecutan en el dispositivo remoto
- [ ] El código de sesión es visible con texto grande (mínimo 48sp) y alto contraste
- [ ] La sesión se anuncia audiblemente: "Sesión remota iniciada. Código: [números]"
- [ ] Existe timeout automático de seguridad (15 minutos sin actividad)
- [ ] El usuario puede cancelar la sesión remota en cualquier momento con botón grande
- [ ] Indicadores visuales claros del estado de conexión (conectando, conectado, desconectado)

#### Criterios de Aceptación Técnico
- [ ] Implementado usando flutter_webrtc package versión 0.9.48+
- [ ] Signaling server implementado con Firebase Firestore
- [ ] STUN servers configurados (stun:stun.l.google.com:19302)
- [ ] Screen capture usando MediaProjection API (Android) vía Platform Channel
- [ ] Control remoto implementado con AccessibilityService.dispatchGesture()
- [ ] Códigos de sesión generados aleatoriamente (6 dígitos, sin ambigüedades: sin O/0, I/1)
- [ ] Sesiones almacenadas en Firestore con TTL de 15 minutos
- [ ] Transmisión de video en resolución adaptativa (360p-720p según ancho de banda)
- [ ] Encriptación DTLS-SRTP habilitada por defecto en WebRTC
- [ ] Manejo de reconexión automática ante pérdida temporal de red (<10 segundos)
- [ ] Logs estructurados para debugging de conexiones

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si no hay conexión a internet?
  - Mostrar error claro: "No hay conexión a internet. Conéctate a WiFi o datos móviles"
  - Anunciar error con TTS
  - Deshabilitar botón de iniciar sesión remota
- ¿Qué pasa si el usuario niega permiso de captura de pantalla?
  - Mostrar tutorial visual paso a paso
  - Explicar con TTS: "Para compartir tu pantalla, necesito permiso. Te llevaré a la configuración"
  - Proveer botón para abrir configuración nuevamente
- ¿Qué pasa si el código de sesión es inválido o expiró?
  - Mensaje claro: "El código no es válido o expiró. Solicita un nuevo código"
  - Permitir reintentar inmediatamente
- ¿Qué pasa si la conexión se cae durante la sesión?
  - Intentar reconectar automáticamente (máximo 3 intentos en 30 segundos)
  - Notificar al usuario: "Conexión perdida. Reintentando..."
  - Si falla: "Sesión terminada. Genera un nuevo código si necesitas ayuda"
- ¿Qué pasa si el dispositivo está en red 3G/4G con ancho de banda limitado?
  - Reducir calidad de video automáticamente
  - Mostrar advertencia: "Conexión lenta. La calidad de video puede ser baja"

#### Dependencias Técnicas
- **Permisos requeridos:**
  - android.permission.INTERNET
  - android.permission.RECORD_AUDIO (para futuro audio bidireccional)
  - android.permission.FOREGROUND_SERVICE
  - Permiso de captura de pantalla (MediaProjection)
  - Permiso de AccessibilityService (para control remoto)
- **APIs/SDKs necesarios:**
  - flutter_webrtc: ^0.9.48
  - Firebase Firestore SDK
  - MediaProjection API (Android)
  - AccessibilityService API (Android)
- **Servicios de terceros:**
  - Firebase Firestore (signaling)
  - STUN servers (Google públicos)

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [ ] En pruebas
- [ ] Listo

---

### FUNCIONALIDAD 2.3: Compartir pantalla desde iOS (anfitrión) 🔮

**Estatus:** Pendiente (anotado el 9 dic 2026). Hoy solo el anfitrión Android funciona.

**Situación actual en iOS**
- Firebase no está configurado para iOS (`DefaultFirebaseOptions have not been configured for iOS`).
  La app arranca, pero al abrir el control remoto falla con `[core/no-app]` al crear
  `FirebaseSignalingService` (Firestore).
- No hay captura de pantalla: en iOS no existe MediaProjection.

**Qué hace falta (las dos partes; la 1 sola no basta)**
1. **Firebase en iOS (~15 min):** registrar la app iOS en la consola de Firebase con el bundle id,
   descargar `GoogleService-Info.plist`, añadirlo a `ios/Runner` en Xcode y completar la
   entrada `ios` de `lib/firebase_options.dart`.
2. **Captura de pantalla con ReplayKit (trabajo grande):**
   - Broadcast Upload Extension: target nuevo en Xcode con código Swift propio, App Group
     y firma propia.
   - La extensión tiene un límite de memoria de ~50 MB; el vídeo debe pasar de ahí a WebRTC
     (`flutter_webrtc` lo soporta con configuración específica).
   - El usuario inicia la emisión desde el selector del sistema (la app no puede hacerlo
     sola): hay que diseñar ese flujo para personas mayores y probarlo con VoiceOver.
   - Solo lectura: iOS no permite control remoto con toques desde el visor.
   - Probar en dispositivo real (el simulador no emite).

**Mientras tanto (pendiente de decidir)**
- En iOS, mostrar "Esta función aún no está disponible en iPhone" en lugar de la pantalla
  de error de Firebase.

**Referencias:** `CLAUDE.md` § Limitaciones de Plataforma (iOS: screen sharing solo lectura).

---

### FUNCIONALIDAD 3: Interfaz Accesible Básica

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero una interfaz con botones grandes, texto legible y navegable solo con TalkBack
Para poder usar la aplicación de forma independiente sin necesidad de ver claramente la pantalla
```

#### Criterios de Aceptación Funcional
- [ ] Todos los botones tienen altura mínima de 80dp
- [ ] Todo el texto tiene tamaño mínimo de 24sp
- [ ] El contraste entre texto y fondo cumple WCAG 2.1 nivel AA (mínimo 4.5:1)
- [ ] Modo de alto contraste configurable desde la pantalla de inicio
- [ ] Navegación completa posible usando solo TalkBack (sin mirar pantalla)
- [ ] Cada elemento interactivo tiene Semantics con label y hint descriptivos
- [ ] Los botones se anuncian correctamente con TalkBack (rol de "botón")
- [ ] El espacio entre elementos táctiles es mínimo 16dp
- [ ] No hay dependencia de color únicamente para comunicar información
- [ ] Todos los íconos tienen etiquetas de texto descriptivas
- [ ] La app pasa Android Accessibility Scanner sin warnings críticos
- [ ] Timeouts de al menos 30 segundos para acciones que requieren confirmación

#### Criterios de Aceptación Técnico
- [ ] Implementado usando Material Design 3 con ColorScheme.highContrastLight()
- [ ] Todos los widgets interactivos envueltos en Semantics
- [ ] Tamaño de botones: minimumSize: Size(200, 80) en ElevatedButton.styleFrom()
- [ ] TextStyle con fontSize mínimo de 24.0
- [ ] Contraste configurado en ThemeData.colorScheme
- [ ] Orden de foco configurado con OrdinalSortKey donde sea necesario
- [ ] Animaciones respetan MediaQuery.disableAnimations
- [ ] Probado con `flutter run --analyze-accessibility`
- [ ] Compatible con gestos de TalkBack:
  - Swipe derecha/izquierda: navegación entre elementos
  - Doble tap: activar elemento
  - Dos dedos swipe up: scroll hacia arriba
- [ ] Pantallas principales:
  - home_screen.dart: Menú principal con botones grandes
  - remote_control_screen.dart: Código de sesión grande + botón cancelar
  - voice_command_screen.dart: Botón micrófono grande + feedback visual
  - whatsapp_screen.dart: Lista de contactos frecuentes

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si TalkBack no está activado?
  - Mostrar tutorial al primer inicio: "Para mejor experiencia, activa TalkBack"
  - Proveer botón directo a configuración de accesibilidad
- ¿Qué pasa si el usuario tiene configurado texto del sistema extra grande?
  - La UI debe adaptarse sin romper layout
  - Testar con scaling 2.0x en configuración Android
- ¿Qué pasa si el dispositivo tiene pantalla muy pequeña (<5 pulgadas)?
  - Permitir scroll vertical en todas las pantallas
  - Mantener tamaños mínimos (no reducir botones)
- ¿Qué pasa si el usuario toca accidentalmente botones adyacentes?
  - Espacio mínimo 16dp reduce probabilidad
  - Confirmación para acciones críticas (ej: cancelar sesión remota)

#### Dependencias Técnicas
- **Permisos requeridos:** Ninguno específico (UI base)
- **APIs/SDKs necesarios:**
  - Flutter Material Design 3
  - Flutter Semantics API
  - Android TalkBack (del sistema)
- **Servicios de terceros:**
  - Android Accessibility Scanner (para testing)

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [ ] En pruebas
- [ ] Listo

---

### FUNCIONALIDAD 3.1: Menú Principal Numerado ✅

**Documentación:** [FUNCIONALIDAD_3.1_MENU_PRINCIPAL.md](./FUNCIONALIDAD_3.1_MENU_PRINCIPAL.md)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero que la pantalla principal sea una lista de opciones grandes y numeradas
Para poder llegar a cada función siguiendo instrucciones simples ("toca 1 y luego 3"),
como en el menú de una centralita, también cuando un familiar me guía por teléfono
```

#### Criterios de Aceptación
- [x] Home: 1 Asistencia, 2 Información, 3 WhatsApp, 4 Configuración + botón de voz fijo
- [x] Submenús numerados con botón "Volver" grande y título con número
- [x] Un color por categoría con contraste ≥ 4.5:1 (test automático); número + icono + texto
- [x] Alto contraste: negro, borde blanco, texto amarillo
- [x] TalkBack: "Opción N, X" + sugerencia con el contenido
- [x] Lectura del submenú al entrar (solo sin TalkBack)
- [x] Botones y voz comparten implementación (`runCommand`)
- [x] Barra superior con contraste en toda la app (antes blanco sobre blanco)
- [x] "Abrir WhatsApp" abre WhatsApp de verdad
- [x] "Silencio" deja la voz al 10 %
- [ ] Testing manual con TalkBack en dispositivo

#### Siguiente paso
- [ ] Navegar por voz diciendo "opción 1", "opción 2" (como en una centralita)

---

### FUNCIONALIDAD 4: Sistema de Comandos de Voz (Voice Commands)

**Visión General:**
Sistema completo de interacción por voz que permite a usuarios con baja visión controlar la app mediante comandos naturales. Implementado en fases incrementales desde infraestructura básica hasta asistencia inteligente con LLM.

**Arquitectura de Comandos:**
```dart
enum CommandCategory {
  system,      // Acciones de sistema (contraste, volumen, navegación)
  assistance,  // Ayuda remota, tutoriales
  whatsapp,    // Operaciones de WhatsApp
  visual,      // Asistente visual (descripción de imágenes, OCR)
}

class VoiceCommand {
  CommandCategory category;
  String action;           // ej: "toggle_contrast", "request_help", "open_chat"
  Map<String, dynamic> params;  // ej: {"contact": "María"}
}
```

**Parser Híbrido:**
1. Keywords locales (latencia <50ms, offline) → 80% casos
2. LLM local (si keywords fallan, latencia ~500ms) → 15% casos
3. LLM cloud (contexto complejo, latencia ~2s) → 5% casos

**UX Simplificada:**
- ✅ FAB (FloatingActionButton) push-to-talk en HomeScreen (siempre accesible)
- ✅ Overlay modal durante grabación (feedback visual)
- ❌ NO pantalla dedicada VoiceCommandScreen (sobrecarga cognitiva)

---

### FUNCIONALIDAD 4.1: Voice Command Infrastructure (Core)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero presionar un botón de micrófono y dar comandos simples
Para interactuar con la aplicación sin necesidad de leer texto en pantalla
```

#### Criterios de Aceptación Funcional
- [x] FAB push-to-talk siempre visible en HomeScreen (esquina inferior derecha)
- [x] Overlay modal aparece al presionar FAB con indicador de grabación
- [x] Transcripción en tiempo real se muestra en overlay (texto grande, 28sp)
- [x] Feedback audible confirma cada acción (TTS con flutter_tts)
- [x] Parser híbrido: keywords locales primero, fallback a LLM después
- [ ] Fallback a Android SpeechRecognizer si ElevenLabs falla (4.1.1 - v1.1)
- [x] Usuario puede cancelar con botón X en overlay o diciendo "cancelar"
- [x] Timeout de 10 segundos con reset en cada palabra reconocida
- [x] Comandos básicos reconocidos e implementados:
  - Sistema: "alto contraste" ✅ (toggle de tema dinámico)
  - Asistencia: "solicitar ayuda" ✅ (navegación a RemoteControlHostScreen)
  - WhatsApp: "abrir whatsapp" ⏳ (reconocido, integración pendiente Feature 5)

#### Criterios de Aceptación Técnico
- [x] Implementado con ElevenLabs Scribe v2 (WebSocket API) como STT principal
- [x] flutter_tts (motor nativo) para síntesis de voz (cambio: no ElevenLabs TTS)
- [ ] Fallback a Android SpeechRecognizer cuando: (v1.1 - diseñado pero no implementado)
  - ElevenLabs API retorna error 429 (límite excedido)
  - No hay conexión a internet
  - API key inválida o expirada
- [x] API key almacenada en secrets.dart (gitignored)
- [x] WebSocket connection a wss://api.elevenlabs.io/v1/speech-to-text/realtime
- [x] Audio del micrófono capturado con permission RECORD_AUDIO
- [x] Parser NLP simple (utils/nlp_parser.dart) para extraer intención basado en keywords
- [x] Audio TTS reproducido con flutter_tts (motor nativo Android/iOS)
- [x] Timeout de escucha: 10 segundos, reseteado en cada palabra reconocida
- [x] Heurística de 3 palabras para procesar comando rápidamente
- [x] Logging estructurado con developer.log() en puntos clave
- [x] State management con VoiceCommandProvider (ChangeNotifier)

#### Edge Cases y Manejo de Errores
- ✅ ¿Qué pasa si no hay conexión a internet?
  - ErrorHandlerService muestra error accesible + TTS
  - Futuro (v1.1): Fallback a Android SpeechRecognizer
- ✅ ¿Qué pasa si el usuario niega permiso de micrófono?
  - Implementado: Check en initState() de VoiceCommandScreen
  - ErrorHandlerService muestra diálogo accesible
  - TTS anuncia error de permiso
- ✅ ¿Qué pasa si ElevenLabs retorna error?
  - ErrorHandlerService maneja error centralizado
  - Logging con developer.log()
  - Futuro (v1.1): Fallback automático a Android SpeechRecognizer
- ✅ ¿Qué pasa si el comando no se entiende?
  - TTS: "No entendí el comando. Intenta de nuevo."
  - Lista de comandos disponibles visible en pantalla cuando idle
  - NLPParser retorna CommandType.unknown
- ✅ ¿Qué pasa si el usuario dice "cancelar"?
  - Reconocido con prioridad alta en NLPParser
  - Detiene listening inmediatamente
  - TTS anuncia: "Cancelado"
- ✅ ¿Qué pasa si timeout de 10s se cumple?
  - Timer se resetea en cada palabra reconocida
  - Si 10s sin palabras: detiene listening automáticamente
  - TTS anuncia: "Tiempo agotado"

#### Dependencias Técnicas
- **Permisos requeridos:**
  - android.permission.RECORD_AUDIO ✅
  - android.permission.INTERNET ✅
- **APIs/SDKs necesarios:**
  - ElevenLabs Scribe v2 API (WebSocket) ✅
  - flutter_tts: ^0.0.45 (motor nativo para TTS) ✅
  - web_socket_channel: ^2.4.0 ✅
  - permission_handler: ^11.1.0 ✅
  - provider: ^6.1.1 (state management) ✅
  - Android SpeechRecognizer (fallback v1.1) ⏳
- **Servicios de terceros:**
  - ElevenLabs API (requiere API key válida en secrets.dart) ✅

#### Archivos Implementados (4.1 Core)
- ✅ `lib/models/command.dart` - Modelo base VoiceCommand con category + action + params
- ✅ `lib/utils/nlp_parser.dart` - Parser híbrido keywords → LLM
- ✅ `lib/providers/voice_command_provider.dart` - State management con timeout
- ✅ `lib/screens/voice_command_screen.dart` - **DEPRECADO** (reemplazar con FAB + overlay)
- ✅ `lib/services/elevenlabs_service.dart` - STT via WebSocket
- ✅ `lib/services/tts/` - TTS abstraction con flutter_tts
- ✅ `test/utils/nlp_parser_test.dart` - Unit tests del parser

#### Refactorización Pendiente (UX Simplificada)
- ⏳ Reemplazar VoiceCommandScreen con FAB en HomeScreen
- ⏳ Crear VoiceOverlay widget modal para feedback de grabación
- ⏳ Migrar lógica de VoiceCommandProvider a nueva UX

#### Estatus 4.1
- [x] Core implementado (18 ene 2026)
- [ ] Refactorización UX a FAB (pendiente)
- [ ] Testing con usuarios reales

---

### FUNCIONALIDAD 4.2: System Actions (Comandos de Sistema) ✅

**Completado en 4.1 (18 ene 2026) y 4.5 (25 ene 2026)**

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero controlar configuraciones de la app por voz
Para ajustar contraste, volumen y navegar sin tocar la pantalla
```

#### Criterios de Aceptación Funcional
- [x] "Alto contraste" / "Activar contraste" → Cambia tema a high contrast (4.1)
- [x] "Subir volumen" / "Bajar volumen" → Ajusta volumen TTS (4.1)
- [x] "Volumen al máximo" / "Silencio" → Ajusta volumen absoluto (4.1)
- [x] "Volumen al X por ciento" → Ajusta volumen específico (4.1)
- [x] Feedback TTS confirma cada acción de sistema (4.1)

#### Criterios de Aceptación Técnico
- [x] ThemeProvider para gestionar cambio de tema (4.1)
- [x] Integración con TTSService para ajuste de volumen (4.1)
- [x] Keywords en NLPParser con prioridades (4.1)

#### Archivos Creados
- [x] `lib/providers/theme_provider.dart` (4.1)
- [x] `lib/models/app_theme.dart` (4.1)
- [x] Actualizado `lib/utils/nlp_parser.dart` (4.1)

#### Estatus 4.2
- [x] **COMPLETADO** ✅ (funcionalidad integrada en 4.1 y 4.5)

---

### FUNCIONALIDAD 4.3: Assistance Actions (Comandos de Ayuda) ✅

**Completado en 4.1 (18 ene 2026)**

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero solicitar ayuda remota por voz
Para que mi familiar se conecte sin necesidad de navegar manualmente
```

#### Criterios de Aceptación Funcional
- [x] "Solicitar ayuda" / "Necesito ayuda" → Navega a RemoteControlHostScreen (4.1)
- [x] "Tutorial" / "Ayuda" → Reproduce tutorial de voz sobre cómo usar la app (4.1)
- [x] "¿Qué puedo decir?" / "Comandos disponibles" → Lista comandos disponibles por voz (4.1)
- [x] Tutorial de voz guiado con pausas entre instrucciones (4.1)
- [x] Lista de comandos actualizada con nuevas funcionalidades (4.5)

#### Criterios de Aceptación Técnico
- [x] CommandType.requestHelp → Reproduce tutorial (4.1)
- [x] CommandType.playTutorial → Reproduce tutorial (4.1)
- [x] CommandType.listCommands → Lista comandos (4.1)
- [x] CommandType.shareScreen → Navegación a RemoteControlHostScreen (4.1)
- [x] TTS dinámico para tutorial y lista de comandos (4.1)
- [x] Tutorial actualizado con comandos de sistema (4.5)
- [x] Lista actualizada con secciones Sistema y Social (4.5)

#### Archivos Modificados
- [x] `lib/providers/voice_command_provider.dart` - Tutorial y lista de comandos (4.1, 4.5)
- [x] `lib/utils/nlp_parser.dart` - Keywords de ayuda (4.1)

#### Estatus 4.3
- [x] **COMPLETADO** ✅ (funcionalidad integrada en 4.1)

---

### FUNCIONALIDAD 4.4: LLM Remote Enhancement (Mejora con LLM Cloud) ✅

**Prioridad: P2 (Post-MVP - v1.1)** → **COMPLETADO 24 ene 2026**

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero dar comandos más naturales y conversacionales
Para no tener que memorizar palabras clave exactas
```

#### Criterios de Aceptación Funcional
- [x] Parser híbrido usa LLM cloud cuando keywords locales fallan
- [x] LLM extrae intención + parámetros de frases complejas
  - Ejemplo: "Quiero hablar con mi hija María" → {type: open_chat, params: {contact: "maría"}}
  - Ejemplo: "necesito que alguien me ayude" → {type: request_help, params: null}
- [ ] LLM mantiene contexto de sesión (conversación multi-turno) → **Deferred to v1.2**
- [x] Latencia objetivo: <3 segundos para comandos complejos
- [x] Fallback a keywords si LLM falla o timeout

#### Criterios de Aceptación Técnico
- [x] Integración con Claude API (Anthropic) - Claude 3 Haiku
- [x] Prompt engineering para extraer structured commands
- [x] Cache de respuestas LLM para comandos frecuentes (TTL 5 min, max 100 entradas)
- [x] Rate limiting y manejo de cuotas de API (timeout 3s, manejo 429)
- [x] Logging de comandos no resueltos para mejorar prompts

#### Archivos Creados
- [x] `lib/services/llm_parser_service.dart` - Cliente Claude API (~180 líneas)
- [x] `lib/services/llm_command_cache.dart` - Cache en memoria (~85 líneas)
- [x] Actualizado `lib/providers/voice_command_provider.dart` con flujo híbrido
- [x] `.claude/docs/manual-test-cases/FUNCIONALIDAD_4.4_LLM_PARSER.md` - 18 test cases

#### Archivos Modificados
- [x] `lib/config/secrets.example.dart` - Claude API key
- [x] `lib/main.dart` - LLMParserService provider injection
- [x] `lib/errors/error_codes.dart` - Códigos LLM
- [x] `lib/errors/error_category.dart` - Categoría LLM
- [x] `lib/utils/error_messages.dart` - Mensajes LLM

#### Estatus 4.4
- [x] Por hacer (Post-MVP)
- [x] Diseño de prompts
- [x] Implementación
- [x] Testing (18 test cases documentados)
- [x] **COMPLETADO** ✅

#### Notas de Implementación
- **Modelo:** Claude 3 Haiku (rápido y económico)
- **Costo:** ~$0.0001 por comando (~$6/mes para 1000 usuarios)
- **Latencia promedio:** 300-1500ms (depende de internet)
- **Cache hit:** <50ms (10-30x más rápido)
- **Variaciones reconocidas:**
  - Request Help: "necesito ayuda", "ayúdenme", "requiero asistencia"
  - Toggle Contrast: "ponme los colores más fuertes", "aumenta el contraste"
  - Volume: "sube el sonido", "baja un poco", "ponlo al máximo"
  - Open WhatsApp: "hablar con María", "llama a Juan", "escríbele a Pedro"

---

### FUNCIONALIDAD 4.5: Comandos de Sistema + Respuestas Sociales + System Prompt Externalizado ✅

**Prioridad: P1 (Alta - MVP)** → **COMPLETADO 25 ene 2026**

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero obtener información del sistema (hora, fecha, batería) y dar comandos sociales básicos por voz
Para usar la app de forma más completa sin necesidad de acceder a configuraciones
```

#### Criterios de Aceptación Funcional
- [x] **Comandos de Sistema:**
  - [x] "Qué hora es" → Anuncia hora en formato accesible ("2:30 de la tarde")
  - [x] "Qué día es hoy" → Anuncia fecha completa ("25 de enero de 2026")
  - [x] "Cuánta batería tengo" → Anuncia nivel de batería ("75 por ciento")
- [x] **Respuestas Sociales (LIMITADO - solo 2):**
  - [x] "Gracias" → Responde "De nada, para eso estoy"
  - [x] "Adiós" → Responde "Hasta luego"
- [x] **Rechazo de Conversaciones:**
  - [x] Saludos sin objetivo ("hola", "buenos días") → Rechaza amablemente y sugiere comandos
  - [x] No mantiene conversaciones casuales
- [x] **Contador de Comandos Unknown:**
  - [x] 3 comandos unknown consecutivos → Ayuda proactiva (reproduce lista de comandos)
  - [x] Contador se resetea con cualquier comando válido
- [x] **System Prompt Externalizado:**
  - [x] Prompt movido a `/lib/prompts/llm_system_prompt.dart`
  - [x] Lazy loading + cache en memoria
  - [x] Incluye todos los comandos nuevos en el prompt

#### Criterios de Aceptación Técnico
- [x] **Platform Channel Kotlin → Flutter:**
  - [x] `SystemInfoService` con 3 métodos: getTime(), getDate(), getBatteryLevel()
  - [x] Channel: `"com.accessibilityapp/system_info"`
  - [x] Formatos accesibles implementados en Kotlin
- [x] **6 Nuevos CommandType:**
  - [x] Sistema: getTime, getDate, getBatteryLevel
  - [x] Social: thankYou, goodbye
  - [x] Rechazo: conversationRejected
- [x] **Parser Local (NLPParser):**
  - [x] Keywords para sistema, social y saludos
  - [x] Prioridades actualizadas (1-12)
  - [x] Detección de saludos sin objetivo
- [x] **VoiceCommandProvider:**
  - [x] Contador `_consecutiveUnknownCommands` con threshold de 3
  - [x] Métodos helper: `_incrementUnknownCounter()`, `_resetUnknownCounter()`
  - [x] Ejecución de 7 nuevos casos de comando
  - [x] Reset en TODOS los comandos exitosos
- [x] **Tutorial y Lista Actualizados:**
  - [x] Tutorial menciona comandos de sistema
  - [x] Lista de comandos incluye secciones de Sistema y Social
- [x] **LLM Parser:**
  - [x] System prompt externalizado
  - [x] Mapeo de 6 nuevos tipos de comando
  - [x] Reglas explícitas para rechazar conversaciones

#### Archivos Creados (4)
- [x] `lib/prompts/llm_system_prompt.dart` - Loader de prompt con cache
- [x] `lib/services/system_info_service.dart` - Platform channel Flutter
- [x] `.claude/docs/manual-test-cases/FUNCIONALIDAD_4.5_SISTEMA_SOCIAL.md` - 24 test cases

#### Archivos Modificados (6)
- [x] `lib/models/command.dart` - +6 CommandType enums
- [x] `lib/utils/nlp_parser.dart` - +6 keywords + prioridades
- [x] `lib/services/llm_parser_service.dart` - Usa prompt externo + mapeo nuevos tipos
- [x] `lib/providers/voice_command_provider.dart` - Contador + ejecución + reseteos
- [x] `android/app/src/main/kotlin/com/accessibilityapp/lamb/MainActivity.kt` - +1 channel + 3 métodos
- [x] `lib/main.dart` - SystemInfoService injection

#### Estatus 4.5
- [x] Diseño completado (25 ene 2026)
- [x] Implementación (25 ene 2026)
- [x] Testing (24 test cases documentados)
- [x] **COMPLETADO** ✅

#### Notas de Implementación
- **Formatos accesibles:** "2:30 de la tarde" no "14:30", "25 de enero" no "25/01"
- **Respuestas sociales limitadas:** Solo gracias y adiós (no conversaciones)
- **Rechazo amable:** Redirige a comandos disponibles
- **Ayuda proactiva:** Después de 3 fallos, reproduce lista automáticamente
- **System prompt:** Fácilmente editable, versionable en git
- **Compatibilidad:** Android 7.0+ (API 21+)
- **Tiempo real:** 2 horas vs 4-5 días estimados ✅

---

### FUNCIONALIDAD 4.6: Listado de Comandos por Categorías ✅

**Prioridad: P1 (Alta - MVP)** → **COMPLETADO 04 feb 2026**

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero escuchar los comandos disponibles organizados por categoría
Para entender mejor qué puedo hacer y no sentirme abrumado con una lista larga
```

#### Criterios de Aceptación Funcional
- [x] **Comando intro de categorías:**
  - [x] "comandos disponibles" / "qué puedo hacer" → Intro corto (~30s) mencionando 5 categorías
  - [x] Explica cómo acceder a cada categoría: "Di 'comandos de' seguido de una categoría"
- [x] **Comandos por categoría específica:**
  - [x] "comandos de asistencia" → Lista: compartir pantalla, tutorial
  - [x] "comandos de whatsapp" → Lista: abrir whatsapp
  - [x] "comandos de volumen" → Lista: subir/bajar, máximo, silencio, porcentaje
  - [x] "comandos de información" → Lista: hora, fecha, batería
  - [x] "comandos de ajustes" → Lista: alto contraste, cancelar, gracias, adiós
- [x] **Lista completa:**
  - [x] "todos los comandos" / "lista completa" → Lista completa de todos los comandos (~90-120s)
- [x] **UI agrupada por categorías:**
  - [x] 5 secciones con iconos distintivos (support_agent, chat, volume_up, info_outline, settings)
  - [x] Cada categoría con borde coloreado y título visible
  - [x] Nota informativa sobre cómo escuchar por categoría

#### Criterios de Aceptación Técnico
- [x] **6 Nuevos CommandType:**
  - [x] `listAllCommands` → Lista completa
  - [x] `listCategoryAssistance` → Categoría asistencia
  - [x] `listCategoryWhatsapp` → Categoría WhatsApp
  - [x] `listCategoryVolume` → Categoría volumen
  - [x] `listCategoryInfo` → Categoría información
  - [x] `listCategorySettings` → Categoría ajustes
- [x] **7 Métodos TTS en VoiceCommandProvider:**
  - [x] `_listAvailableCommands()` → Intro corto (refactorizado)
  - [x] `_listAllCommands()` → Lista completa
  - [x] `_listCategoryAssistance()` → Solo asistencia
  - [x] `_listCategoryWhatsapp()` → Solo WhatsApp
  - [x] `_listCategoryVolume()` → Solo volumen
  - [x] `_listCategoryInfo()` → Solo información
  - [x] `_listCategorySettings()` → Solo ajustes
- [x] **NLP Parser:**
  - [x] Keywords para cada categoría con prioridad correcta
  - [x] "comandos de X" procesado ANTES de "comandos" genérico
  - [x] "todos los comandos" procesado ANTES de "comandos" genérico
- [x] **LLM System Prompt:**
  - [x] 7 nuevos tipos de comando documentados
  - [x] Ejemplos de parsing para categorías
- [x] **UI Rediseñada:**
  - [x] `_buildCommandsHelp()` refactorizado con categorías
  - [x] `_buildCategorySection()` widget reutilizable
  - [x] Iconos y colores distintivos por categoría
  - [x] Semantics container para cada categoría (TalkBack)

#### Archivos Modificados (6)
- [x] `lib/models/command.dart` - +6 CommandType enums
- [x] `lib/prompts/llm_system_prompt.dart` - Nuevos tipos y ejemplos
- [x] `lib/providers/voice_command_provider.dart` - +7 métodos TTS + switch cases
- [x] `lib/screens/voice_command_screen.dart` - UI categorizada con iconos
- [x] `lib/utils/nlp_parser.dart` - +6 keyword sets con prioridades
- [x] `.claude/docs/manual-test-cases/FUNCIONALIDAD_4.1_COMANDOS_DE_VOZ.md` - +5 test cases

#### Test Cases (5 nuevos)
- [x] TC-VOICE-021: TTS intro de categorías
- [x] TC-VOICE-022: TTS categoría específica (Asistencia)
- [x] TC-VOICE-023: TTS lista completa
- [x] TC-VOICE-024: UI muestra categorías agrupadas
- [x] TC-VOICE-025: Categorías adicionales funcionan correctamente

#### Estatus 4.6
- [x] Diseño completado
- [x] Implementación
- [x] Testing documentado
- [x] **COMPLETADO** ✅ (04 feb 2026)

#### Notas de Implementación
- **UX mejorada:** Intro corto evita abrumar al usuario
- **Escalable:** Fácil agregar nuevas categorías
- **Consistente:** Misma estructura en TTS y UI
- **Accesible:** Semantics container en cada categoría

---

### FUNCIONALIDAD 4.7: Firebase Analytics (Tracking de Comandos)

**Prioridad: P2 (Post-MVP - v1.2)** *(Renumerado desde 4.6)*

#### Historia de Usuario
```
Como desarrollador del proyecto
Quiero analizar qué comandos usan más los usuarios
Para mejorar el parser y priorizar nuevas funcionalidades
```

#### Criterios de Aceptación Funcional
- [ ] Todos los comandos reconocidos se loggean en Firebase Analytics
- [ ] Comandos no reconocidos se reportan con transcripción completa
- [ ] Dashboard en Firebase muestra:
  - Top 10 comandos más usados
  - Tasa de éxito del parser (keywords vs LLM vs unknown)
  - Latencia promedio por tipo de parser
- [ ] Privacy-compliant: NO loggear contenido sensible (nombres, mensajes)

#### Criterios de Aceptación Técnico
- [ ] Firebase Analytics SDK integrado
- [ ] Eventos custom: command_recognized, command_failed, parser_fallback
- [ ] Parámetros: category, action, parser_type, latency_ms
- [ ] Consent management para GDPR/CCPA
- [ ] Agregación semanal de métricas

#### Archivos a Crear
- `lib/services/analytics_service.dart` - Wrapper de Firebase Analytics
- `lib/models/command_analytics.dart` - Modelo para eventos

#### Estatus 4.7
- [ ] Por hacer (Post-MVP v1.2)
- [ ] Firebase Analytics setup
- [ ] Implementación
- [ ] Dashboard configurado

---

### FUNCIONALIDAD 5: Integración WhatsApp (Deep Links + Voice Commands)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero abrir WhatsApp y mis chats frecuentes por voz o botón grande
Para comunicarme con mis contactos sin necesidad de buscar manualmente
```

#### Criterios de Aceptación Funcional
- [x] "Abrir WhatsApp" por voz → Abre la app (platform channel implementado)
- [ ] "Abrir chat de [nombre]" por voz → Abre chat específico si tiene número guardado
- [ ] Lista de contactos frecuentes (máximo 6-8) con botones grandes 80dp
- [ ] Al presionar contacto, abre WhatsApp en el chat específico
- [ ] Si WhatsApp no instalado: mensaje claro + TTS "WhatsApp no está instalado"
- [ ] Feedback audible confirma: "Abriendo WhatsApp de María"
- [ ] Familiar puede ayudar remotamente a configurar contactos frecuentes
- [ ] Comandos de voz integrados con CommandCategory.whatsapp

#### Criterios de Aceptación Técnico
- [ ] Implementado usando deep links de WhatsApp: whatsapp:// y wa.me/
- [ ] NO requiere AccessibilityService (reservado para v1.0)
- [ ] Lista de contactos almacenada localmente en Hive
- [ ] Estructura de datos: Map<String, String> → {"María": "+521234567890"}
- [ ] Intent de Android para abrir WhatsApp:
  - General: Intent(Intent.ACTION_VIEW, Uri.parse("whatsapp://"))
  - Chat específico: Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/$phoneNumber"))
- [ ] Validación de formato de número telefónico (incluye código de país)
- [ ] Platform Channel: whatsAppService.openApp() y openChat(phoneNumber)
- [ ] Detección de instalación de WhatsApp vía PackageManager
- [ ] UI de configuración de contactos con formulario accesible:
  - Campo nombre (Semantics label)
  - Campo número con teclado numérico
  - Validación en tiempo real
- [ ] Parser NLP extrae nombre de contacto del comando de voz

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si WhatsApp no está instalado?
  - Verificar con PackageManager antes de intentar abrir
  - Mensaje claro: "WhatsApp no está instalado. ¿Quieres instalarlo?"
  - Botón directo a Google Play Store
  - TTS: "WhatsApp no encontrado en tu dispositivo"
- ¿Qué pasa si el número telefónico no tiene código de país?
  - Agregar código de país por defecto (configurable: ej. +52 para México)
  - Mostrar advertencia si el formato parece incorrecto
- ¿Qué pasa si el contacto dice un nombre que no está en la lista?
  - TTS: "No encontré contacto llamado [nombre]. ¿Quieres agregarlo?"
  - Mostrar lista de contactos disponibles
- ¿Qué pasa si el usuario no tiene contactos configurados?
  - Tutorial inicial: "Configura tus contactos frecuentes para acceso rápido"
  - Permitir que el familiar configure remotamente via control remoto
  - Botón grande "Agregar contacto" en pantalla WhatsApp
- ¿Qué pasa si WhatsApp está bloqueado o crashea?
  - Error manejado por Android (fuera de nuestro control)
  - Si Intent falla: "No se pudo abrir WhatsApp. Intenta de nuevo"

#### Dependencias Técnicas
- **Permisos requeridos:** Ninguno específico (solo Intents)
- **APIs/SDKs necesarios:**
  - Android Intent API
  - Android PackageManager
  - Hive (base de datos local): ^2.2.3
  - WhatsApp deep links (documentación: https://faq.whatsapp.com/general/chats/how-to-use-click-to-chat)
- **Servicios de terceros:**
  - WhatsApp instalado en el dispositivo (validación requerida)

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [ ] En pruebas
- [ ] Listo

---

### FUNCIONALIDAD 6: Asistente Visual (Visual Assistant)

**Prioridad: P3 (Post-MVP - v2.0)**

#### Visión General
Asistente visual basado en ML/AI que ayuda a usuarios con baja visión a "ver" mediante descripciones de voz. Utiliza la cámara del dispositivo + modelos de IA para describir escenas, leer texto y detectar objetos.

**Stack Tecnológico:**
- **ML Kit (Google):** OCR, object detection, image labeling (on-device, gratis)
- **Claude Vision API (Anthropic):** Descripción detallada de imágenes (cloud, más preciso)
- **Gemini Vision (Google):** Alternativa a Claude Vision

---

### FUNCIONALIDAD 6.1: Image Description (Descripción de Imágenes)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero que la app me describa lo que ve la cámara
Para entender mi entorno sin necesidad de ver claramente
```

#### Criterios de Aceptación Funcional
- [ ] Comando de voz: "¿Qué ves?" o "Describe lo que ves"
- [ ] App captura foto con cámara trasera automáticamente
- [ ] Envía imagen a Claude Vision API o Gemini Vision
- [ ] TTS lee descripción detallada: "Veo una mesa con dos tazas de café, un celular y un periódico"
- [ ] Usuario puede pedir más detalles: "¿De qué color es la taza?"
- [ ] Funciona en interiores y exteriores
- [ ] Feedback audible mientras procesa: "Analizando imagen..."

#### Criterios de Aceptación Técnico
- [ ] CommandCategory.visual con action: describe_image
- [ ] Integración con camera plugin para captura de foto
- [ ] Cliente HTTP para Claude Vision API o Gemini Vision API
- [ ] Compresión de imagen antes de enviar (reducir costos)
- [ ] Cache de descripciones para misma escena (evitar llamadas repetidas)
- [ ] Timeout de 10 segundos, fallback a "No pude analizar la imagen"

#### Archivos a Crear
- `lib/services/vision_service.dart` - Cliente para Vision API
- `lib/utils/image_processor.dart` - Compresión y preprocessing
- `lib/screens/visual_assistant_screen.dart` - UI con preview de cámara

#### Estatus 6.1
- [ ] Por hacer (v2.0)
- [ ] Implementación
- [ ] Testing

---

### FUNCIONALIDAD 6.2: OCR & Text Reading (Lectura de Texto)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero que la app lea texto de documentos, etiquetas o pantallas
Para acceder a información escrita sin necesidad de lentes especiales
```

#### Criterios de Aceptación Funcional
- [ ] Comando de voz: "Lee esto" o "¿Qué dice aquí?"
- [ ] App captura foto enfocada en texto
- [ ] Extrae texto usando ML Kit OCR (on-device, instantáneo)
- [ ] TTS lee el texto extraído en voz alta
- [ ] Soporta texto impreso y digital (pantallas)
- [ ] Idioma: Español e inglés
- [ ] Feedback si no detecta texto: "No encuentro texto legible"

#### Criterios de Aceptación Técnico
- [ ] CommandCategory.visual con action: read_text
- [ ] Integración con ML Kit Text Recognition v2
- [ ] On-device processing (sin enviar a cloud, más rápido)
- [ ] Detección automática de idioma
- [ ] Highlight de texto detectado en preview (opcional)

#### Archivos a Crear
- `lib/services/ocr_service.dart` - ML Kit OCR wrapper
- Actualizar `lib/services/vision_service.dart`

#### Estatus 6.2
- [ ] Por hacer (v2.0)
- [ ] Implementación
- [ ] Testing

---

### FUNCIONALIDAD 6.3: Object Detection (Detección de Objetos)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero identificar objetos comunes en mi entorno
Para encontrar cosas como mis llaves, medicamentos o control remoto
```

#### Criterios de Aceptación Funcional
- [ ] Comando de voz: "¿Dónde están mis llaves?" o "Busca mi celular"
- [ ] App usa cámara para detectar objetos en tiempo real
- [ ] ML Kit Image Labeling identifica objetos visibles
- [ ] TTS anuncia: "Veo un celular a la izquierda, unas llaves en el centro"
- [ ] Feedback de dirección relativa (izquierda/derecha/centro)
- [ ] Soporta 400+ categorías de objetos comunes

#### Criterios de Aceptación Técnico
- [ ] CommandCategory.visual con action: detect_object
- [ ] Integración con ML Kit Object Detection & Tracking
- [ ] Procesamiento on-device en tiempo real (30fps ideal)
- [ ] Mapeo de coordenadas a direcciones relativas
- [ ] Filtrado de objetos por relevancia (priorizar objetivo de búsqueda)

#### Archivos a Crear
- `lib/services/object_detection_service.dart` - ML Kit wrapper
- Actualizar `lib/providers/voice_command_provider.dart` con visual commands

#### Estatus 6.3
- [ ] Por hacer (v2.0)
- [ ] Implementación
- [ ] Testing

---

### FUNCIONALIDAD 6.4: Lector de Fotos de la Galería 🧪

**Documentación:** [FUNCIONALIDAD_6.4_LECTOR_FOTOS.md](./FUNCIONALIDAD_6.4_LECTOR_FOTOS.md)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero que la app me lea en voz alta las fotos de mi galería
(capturas de chats, fotos, resultados de análisis e informes médicos)
Para entender lo que me envían sin tener que ver la pantalla
```

#### Criterios de Aceptación Funcional (Fase 1)
- [x] Acceso desde la pantalla principal (botón "Leer mis fotos") y por voz ("leer mis fotos")
- [x] Pide permiso de fotos y explica cómo activarlo si se deniega
- [x] Fotos a pantalla completa, navegación deslizando o con botones Anterior/Siguiente
- [x] Tras 2 s en una foto (configurable) la IA la interpreta y se lee con TTS
- [x] Identifica el tipo: captura de chat, foto, resultados médicos, documento
- [x] Resultados médicos: lee cada valor y señala los que están fuera de rango (sin diagnosticar)
- [x] Feedback audible mientras procesa: "Leyendo la foto, un momento"
- [x] Botón Repetir / Detener / Reintentar

#### Criterios de Aceptación Técnico
- [x] `VisionService` abstracto + `VisionServiceFactory` (Claude por defecto, OpenAI-compatible configurable)
- [x] Imagen reescalada a ~1568px JPEG antes de enviar (reducir costos)
- [x] Caché de descripciones en memoria (sin coste al volver a una foto)
- [x] Errores vía `ErrorHandlerService`, sin reintentos automáticos
- [x] Tests unitarios y de widget

#### Fase 2
- [x] Preguntar por voz sobre la foto actual ("¿cuánto sale el colesterol?")
  - Botón "Preguntar sobre la foto": mantener pulsado, o tocar/tocar (TalkBack)
  - Historial por foto en memoria, prompt caching de la imagen
- [x] Zoom (modo "Ampliar foto" con pellizco y desplazamiento)
- [x] Actualizar declaración de privacidad (texto en `CLAUDE.md` y en el doc de la funcionalidad)
- [ ] Reflejarla en la política de privacidad pública y en "Seguridad de los datos" de Play Console (al publicar)
- [x] Prerrequisito: capa de IA unificada ([ADR-001](./adr/ADR-001-capa-ia-unificada.md))

#### Estatus 6.4
- [ ] Por hacer
- [x] Implementación (Fase 1)
- [x] Implementación (Fase 2)
- [ ] Testing manual con TalkBack

---

### FUNCIONALIDAD 6.5: Leer Cualquier Pantalla (fuera de la app) 🔮

**Prioridad:** Post-MVP. Evolución de la 6.4.
**Depende de:** [ADR-001](./adr/ADR-001-capa-ia-unificada.md) (capa de IA unificada ✅ hecha), Funcionalidad 8 (AccessibilityService)

#### Historia de Usuario
```
Como adulto mayor con baja visión
Quiero que, esté en la app que esté (WhatsApp, el banco, el correo, la web del médico),
con un gesto o botón la app me lea lo que hay en pantalla
Para no tener que hacer una captura, abrir la galería y buscarla
```

#### Flujo propuesto
1. El usuario está en otra app (por ejemplo, un PDF de resultados en el correo).
2. Activa un **disparador** (ver opciones abajo).
3. La app **captura la pantalla** sin guardarla en la galería.
4. Se reutiliza la lógica de la 6.4: `ImageReaderService.describeImage(bytes)` + TTS, con un prompt adaptado ("lee la pantalla actual").
5. El usuario sigue en la otra app mientras escucha la lectura.

#### Opciones técnicas de captura

| Opción | Android | Pros | Contras |
|---|---|---|---|
| `AccessibilityService.takeScreenshot()` | 11+ (API 30) | Sin diálogo de consentimiento cada vez. El AccessibilityService ya está planificado (Funcionalidad 8). | No llega a Android 7-10 (minSdk 24). Requiere `canTakeScreenshot="true"` y declaración en Google Play. |
| `MediaProjection` | 5+ | Ya se usa en el control remoto (WebRTC). Cubre todas las versiones. | Diálogo de consentimiento del sistema en cada sesión (más estricto desde Android 14). Requiere foreground service. |

**Recomendación inicial:** `takeScreenshot()` del AccessibilityService en Android 11+, y `MediaProjection` como alternativa para versiones antiguas.

#### Opciones de disparador

| Disparador | Notas |
|---|---|
| **Botón de accesibilidad** del sistema (barra de navegación / gesto) | El más natural para el público objetivo y compatible con TalkBack. Viene con el AccessibilityService. |
| **Burbuja flotante** | Muy visible. Requiere el permiso `SYSTEM_ALERT_WINDOW` ("mostrar sobre otras apps"), que es un paso extra de configuración. |
| **Mosaico de Ajustes rápidos** (`TileService`) | Accesible desde la cortina de notificaciones. |
| **Acción en notificación persistente** | Simple, pero ocupa una notificación fija. |
| Comando de voz siempre activo | ❌ Fuera de alcance: requiere escucha continua (batería y privacidad). |

#### Decisiones abiertas
- **¿Quién habla?** El TTS está en Flutter. Opciones: (a) mantener un `FlutterEngine` en segundo plano desde el servicio nativo, o (b) leer con el TTS nativo de Android desde Kotlin. La (b) es más simple y no saca al usuario de la otra app.
- **¿Dónde se llama a la IA?** Desde Dart, que reutiliza la capa de IA, o desde Kotlin, que duplica el cliente. Preferible Dart, con un engine en segundo plano.
- **Apps protegidas:** las apps con `FLAG_SECURE` (bancos, algunas de salud) devuelven una captura negra. Hay que detectarlo y decir "Esta app no permite leer su pantalla".
- **Privacidad:** la pantalla puede contener datos sensibles de terceros. Hay que mostrar un aviso claro y obtener consentimiento explícito la primera vez, y declararlo en Google Play.

#### Qué se reutiliza de la 6.4
- ✅ `ImageReaderService` (recibe bytes, no depende del origen, prompt inyectable) sobre la capa `LLMClient`
- ✅ Preguntas por voz sobre la imagen (`askAboutImage`), útiles también para una pantalla
- ✅ `ImageDescription` / `ImageKind` (chat, documento, resultados médicos...)
- ✅ Mapeo de errores y mensajes accesibles
- ⚠️ `ImageReaderProvider` es específico de la galería. Para la 6.5 conviene extraer un "pipeline de lectura" (bytes → IA → TTS) reutilizable por ambas.

#### Estatus 6.5
- [x] Idea / spec inicial
- [ ] Spike técnico: `takeScreenshot()` + botón de accesibilidad
- [ ] Implementación



### FUNCIONALIDAD 7: Gestión de Permisos

> **Estado (9 dic 2026):** implementado en parte, con otro enfoque (ver `CHANGELOG.md` 1.7.0).
> En lugar de un tutorial con capturas, la app **pide todos los permisos al arrancar la primera vez** y
> ofrece la pantalla **Estado del teléfono** (botón de información en la cabecera) como checklist
> para quien ayuda. **Auto-aceptar el diálogo de captura de pantalla**: hecho (CHANGELOG 1.8.0),
> verificado en Samsung Android 16; falta probar en otras marcas/versiones.

#### Historia de Usuario
```
Como adulto mayor con poca experiencia técnica
Quiero un tutorial visual paso a paso que me guíe para otorgar los permisos necesarios
Para poder usar todas las funcionalidades sin sentirme perdido en configuraciones complicadas
```

#### Criterios de Aceptación Funcional
- [ ] Al primer inicio, tutorial muestra permisos necesarios uno por uno (no todos juntos)
- [ ] Cada pantalla del tutorial tiene:
  - Explicación simple de POR QUÉ se necesita el permiso (máximo 2 oraciones)
  - Captura de pantalla mostrando DÓNDE tocar
  - Botón grande "Continuar" para ir al siguiente paso
  - Explicación audible con TTS
- [ ] Permisos solicitados en orden:
  1. Micrófono (para comandos de voz)
  2. Accesibilidad (para control remoto y screen sharing)
  3. Captura de pantalla (para sesión remota)
- [ ] La app detecta si el permiso ya fue otorgado y lo salta
- [ ] Si el usuario rechaza un permiso, explica las limitaciones:
  - "Sin micrófono: No podrás usar comandos de voz, pero botones sí funcionan"
- [ ] Botón "Reconfigurar permisos" disponible en pantalla de configuración
- [ ] Tutorial puede saltarse (checkbox "No mostrar de nuevo"), pero con advertencia clara
- [ ] Validación antes de features críticas:
  - Antes de iniciar sesión remota: verificar permiso de Accessibility + Screen Capture
  - Antes de usar comandos de voz: verificar permiso de micrófono

#### Criterios de Aceptación Técnico
- [ ] Implementado usando permission_handler: ^11.1.0
- [ ] Permisos declarados en AndroidManifest.xml:
  - android.permission.RECORD_AUDIO
  - android.permission.INTERNET
  - android.permission.FOREGROUND_SERVICE
  - android.permission.BIND_ACCESSIBILITY_SERVICE
- [ ] Lógica de validación:
  ```dart
  Future<bool> checkMicrophonePermission() async {
    final status = await Permission.microphone.status;
    if (!status.isGranted) {
      final result = await Permission.microphone.request();
      return result.isGranted;
    }
    return true;
  }
  ```
- [ ] Para AccessibilityService (no manejable por permission_handler):
  - Detectar con AccessibilityService.isAccessibilityPermissionEnabled()
  - Abrir configuración con openAccessibilitySettings()
  - Polling cada 2 segundos para detectar cuando se otorgue
- [ ] Tutorial implementado como PageView con 3-4 pantallas
- [ ] Capturas de pantalla incluidas en assets/:
  - assets/tutorials/accessibility_step1.png
  - assets/tutorials/accessibility_step2.png
  - assets/tutorials/screen_capture.png
- [ ] Estado del tutorial almacenado en Hive (no mostrar de nuevo si completado)
- [ ] Deeplinks a configuraciones Android:
  - Settings.ACTION_ACCESSIBILITY_SETTINGS
  - Settings.ACTION_APPLICATION_DETAILS_SETTINGS

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si el usuario rechaza permanentemente un permiso?
  - Detectar con status.isPermanentlyDenied
  - Botón directo a configuración de la app en Android
  - TTS: "Ve a configuración de la app y activa el permiso manualmente"
- ¿Qué pasa si el fabricante (Xiaomi, Huawei) tiene configuraciones extra?
  - Documentar pasos específicos por fabricante en tutorial
  - Detectar fabricante con Build.MANUFACTURER
  - Mostrar instrucciones adicionales: "En Xiaomi, también activa 'Inicio automático'"
- ¿Qué pasa si el usuario sale del tutorial a mitad?
  - Guardar progreso (qué permisos ya se configuraron)
  - Al volver, reanudar desde último paso pendiente
- ¿Qué pasa si Android niega el permiso (política del sistema)?
  - Mostrar mensaje técnico: "El sistema no permite este permiso"
  - Ofrecer alternativas (ej: usar solo botones sin voz)
- ¿Qué pasa si el usuario no entiende las instrucciones?
  - Botón "Ayuda remota" que genera código para que familiar ayude

#### Dependencias Técnicas
- **Permisos requeridos:**
  - android.permission.RECORD_AUDIO
  - android.permission.INTERNET
  - android.permission.FOREGROUND_SERVICE
  - android.permission.BIND_ACCESSIBILITY_SERVICE (especial)
  - Permiso de captura de pantalla (MediaProjection, solicitado en runtime)
- **APIs/SDKs necesarios:**
  - permission_handler: ^11.1.0
  - Android Settings API (para abrir configuraciones)
  - flutter_accessibility_service (para validar AccessibilityService)
- **Servicios de terceros:** Ninguno

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [ ] En pruebas
- [ ] Listo

---

## MATRIZ DE PRIORIDADES

| Funcionalidad | Impacto Usuario | Complejidad Técnica | Prioridad | Estatus | Tiempo Estimado |
|--------------|-----------------|---------------------|-----------|---------|-----------------|
| **1. Setup del Proyecto** | Crítico (base) | Media | **P0** | ✅ Listo | 1 semana |
| **2. WebRTC Control Remoto** | **Crítico (MVP core)** | **Muy Alta** | **P0** | ✅ Listo | 2-3 semanas |
| **3. Interfaz Accesible Básica** | Muy Alto (usabilidad) | Baja-Media | **P0** | ✅ Listo | 1-2 semanas |
| **4.1 Voice Commands (Core)** | Alto (accesibilidad) | Media | **P1** | ✅ Listo | 1 semana |
| **4.2 System Actions** | Medio (conveniencia) | Baja | **P1** | ✅ Listo | 0.5 semana |
| **4.3 Assistance Actions** | Alto (UX crítica) | Media | **P1** | ✅ Listo | 1 semana |
| **4.4 LLM Enhancement** | Medio (mejora) | Alta | **P2** | ✅ Listo | 1-2 semanas |
| **4.5 System + Social + Prompt** | Medio (mejora) | Media | **P1** | ✅ Listo (25 ene) | 2 horas |
| **4.6 Command Categories** | Alto (UX mejora) | Baja | **P1** | ✅ Listo (04 feb) | 3 horas |
| **4.7 Analytics** | Bajo (monitoreo) | Baja | **P2** | Post-MVP v1.2 | 0.5 semana |
| **5. WhatsApp Integration** | Medio (funcionalidad) | Baja-Media | **P1** | 🔜 Pendiente | 1 semana |
| **6.1 Image Description** | Alto (innovación) | Alta | **P3** | v2.0 | 2 semanas |
| **6.2 OCR Text Reading** | Alto (innovación) | Media | **P3** | v2.0 | 1 semana |
| **6.3 Object Detection** | Medio (innovación) | Alta | **P3** | v2.0 | 2 semanas |
| **7. Gestión de Permisos** | Muy Alto (bloqueante) | Media | **P0** | 🔜 Pendiente | 1 semana |

### Notas de Priorización

**P0 (Críticas - Semanas 1-4):**
1. **Setup del Proyecto** (Semana 1): Sin esto, nada funciona
2. **Interfaz Accesible** (Semana 1-2): Define UX de toda la app
3. **Gestión de Permisos** (Semana 2): Bloquea control remoto si no se configura bien
4. **WebRTC Control Remoto** (Semana 3-4): **Valor principal del MVP** - Desbloquea ayuda familiar remota

**P1 (Importantes - Semanas 4-6):**
5. **ElevenLabs STT/TTS** (Semana 5): Mejora accesibilidad significativamente
6. **WhatsApp Deep Links** (Semana 5-6): Complemento útil, puede ser ayudado remotamente

### Dependencias entre Funcionalidades

```
Setup del Proyecto (S1)
    ↓
    ├─→ Interfaz Accesible (S1-2)
    │       ↓
    │   Gestión de Permisos (S2)
    │       ↓
    │   WebRTC Control Remoto (S3-4) ← VALOR CORE MVP
    │
    └─→ ElevenLabs STT/TTS (S5)
            ↓
        WhatsApp Deep Links (S5-6)
```

---

## CRITERIOS DE ÉXITO DEL MVP

### Técnicos
- [ ] 100% funcionalidades P0 completadas y testeadas
- [ ] App compila sin errores ni warnings críticos
- [ ] `flutter analyze` pasa sin issues
- [ ] Android Accessibility Scanner: 0 warnings críticos
- [ ] Latencia control remoto <2 segundos en WiFi
- [ ] 95%+ comandos de voz reconocidos (ambiente con ruido moderado)

### UX / Accesibilidad
- [ ] Navegación completa posible solo con TalkBack (usuario no necesita ver pantalla)
- [ ] Usuario puede generar código de sesión remota en <10 segundos sin ayuda
- [ ] Familiar puede conectarse remotamente en <30 segundos
- [ ] Tutorial de permisos completable por adulto mayor con experiencia técnica limitada
- [ ] Todos los mensajes de error son comprensibles (lenguaje simple, sin jerga técnica)

### Testing con Usuario Real
- [ ] Sesión de testing con usuario objetivo (60+ años, baja visión)
- [ ] Usuario puede solicitar ayuda remota sin asistencia
- [ ] Familiar puede resolver problema real mediante control remoto
- [ ] Feedback documentado y priorizado para v1.0

---

## DEFINICIÓN DE "LISTO" (Definition of Done)

Para que una funcionalidad se considere **LISTO**, debe cumplir:

### Código
- [ ] Código implementado según convenciones de CLAUDE.md
- [ ] Indentación correcta (2 espacios Dart, 4 espacios Kotlin)
- [ ] Nombres de variables/funciones siguen convenciones (camelCase, PascalCase)
- [ ] Sin código comentado ni TODOs sin resolver
- [ ] Logs agregados en puntos clave (Platform Channels, APIs externas)

### Testing
- [ ] Testeado manualmente en dispositivo físico (no solo emulador)
- [ ] Probado con TalkBack activado
- [ ] `flutter run --analyze-accessibility` ejecutado sin warnings críticos
- [ ] Casos de error principales validados (sin conexión, permisos denegados, etc.)

### Accesibilidad
- [ ] Todos los widgets interactivos tienen `Semantics`
- [ ] Botones tienen altura mínima 80dp
- [ ] Texto tiene tamaño mínimo 24sp
- [ ] Contraste cumple WCAG 2.1 nivel AA
- [ ] Navegable completamente con TalkBack

### Documentación
- [ ] Comentarios en código complejo (especialmente Platform Channels)
- [ ] README actualizado si se agregaron dependencias nuevas
- [ ] Secrets documentados en secrets.example.dart

### Integración
- [ ] `git commit` incluye mensaje descriptivo
- [ ] Branch fusionado a main sin conflictos
- [ ] Build APK funciona: `flutter build apk --release`
- [ ] No se commitaron secrets (verificar .gitignore)

---

### FUNCIONALIDAD 7: Configuración de Release para Producción

#### Historia de Usuario
```
Como desarrollador del proyecto
Quiero tener configurada la firma de releases de Android
Para poder publicar la aplicación en Google Play Store de forma segura
```

#### Criterios de Aceptación Funcional
- [ ] Keystore generado y almacenado de forma segura
- [ ] Build de release firmado correctamente funciona
- [ ] APK release puede instalarse en dispositivos de producción
- [ ] Verificación de firma funciona correctamente
- [ ] Documentación completa del proceso de release

#### Criterios de Aceptación Técnico
- [ ] Keystore generado con `keytool` usando parámetros seguros:
  - Algoritmo: RSA
  - Tamaño de clave: 2048 bits
  - Validez: 10000 días (requerido por Google Play)
- [ ] `build.gradle` configurado con `signingConfigs.release`
- [ ] Variables de entorno configuradas en `.env`:
  - `LAMB_KEY_ALIAS`
  - `LAMB_KEY_PASSWORD`
  - `LAMB_KEYSTORE_PATH`
  - `LAMB_STORE_PASSWORD`
- [ ] `.gitignore` actualizado para proteger:
  - `*.jks`
  - `*.keystore`
  - `.env`
- [ ] Archivo `.env.example` creado con template
- [ ] README actualizado con proceso de release
- [ ] Build de release funciona: `flutter build apk --release`
- [ ] Verificación de firma: `jarsigner -verify -verbose -certs app-release.apk`

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si las variables de entorno no están configuradas?
  - Build falla con mensaje claro indicando variables faltantes
  - Mensaje apunta a README con instrucciones
- ¿Qué pasa si el keystore no existe o la ruta es incorrecta?
  - Build falla indicando que el keystore no se encuentra
  - Verificar que la ruta en `.env` es absoluta y correcta
- ¿Qué pasa si las contraseñas son incorrectas?
  - Build falla con error de autenticación
  - No revelar información de seguridad en logs
- ¿Qué pasa si se commitea el keystore accidentalmente?
  - Pre-commit hook debe prevenir commit de archivos sensibles
  - Documentar proceso de rotación de claves si ocurre

#### Dependencias Técnicas
- **Herramientas requeridas:**
  - `keytool` (incluido en JDK)
  - Android SDK Build Tools
- **Servicios de terceros:**
  - Google Play Console (para upload de APK)
- **Seguridad:**
  - Gestor de contraseñas para almacenar passwords del keystore
  - Backup seguro del keystore (si se pierde, no se puede actualizar la app en Play Store)

#### Documentación del Proceso

**Paso 1: Generar Keystore**
```bash
keytool -genkey -v \
  -keystore ~/lamb-release-key.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias lamb-key
```

**Paso 2: Crear archivo .env**
```bash
cp .env.example .env
# Editar .env con valores reales
```

**Paso 3: Configurar build.gradle**
```gradle
android {
    signingConfigs {
        release {
            keyAlias System.getenv("LAMB_KEY_ALIAS")
            keyPassword System.getenv("LAMB_KEY_PASSWORD")
            storeFile file(System.getenv("LAMB_KEYSTORE_PATH"))
            storePassword System.getenv("LAMB_STORE_PASSWORD")
        }
    }
    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled false
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }
}
```

**Paso 4: Build de Release**
```bash
# Cargar variables de entorno
export $(cat .env | xargs)

# Build APK de release
flutter build apk --release

# Verificar firma
jarsigner -verify -verbose -certs build/app/outputs/flutter-apk/app-release.apk
```

#### Checklist de Seguridad
- [ ] Keystore almacenado fuera del repositorio git
- [ ] Keystore respaldado en ubicación segura (cloud encriptado, USB, etc.)
- [ ] Contraseñas almacenadas en gestor de contraseñas
- [ ] Variables de entorno nunca commiteadas
- [ ] `.gitignore` previene commit de archivos sensibles
- [ ] Documentación no contiene contraseñas reales
- [ ] Proceso de rotación de claves documentado

#### Estatus
- [ ] Por hacer
- [ ] En desarrollo
- [ ] En pruebas
- [ ] Listo

#### Prioridad
**P1 (Alta - Pre-Producción):** Debe completarse antes del lanzamiento en Google Play Store, pero no es bloqueante para desarrollo del MVP.

---

## BACKLOG FUTURO (Post-MVP - v1.0)

Estas funcionalidades están fuera del MVP pero documentadas para v1.0 (Semanas 7-12):

### FUNCIONALIDAD 8: AccessibilityService para WhatsApp Automation
- Automatización avanzada: abrir chat por nombre (no número), leer mensajes, enviar mensajes
- **Riesgo:** Muy frágil ante actualizaciones de WhatsApp
- **Prioridad v1.0:** P1 (importante pero no crítica, deep links cubren necesidad básica)

### FUNCIONALIDAD 9: Comandos de Voz Expandidos
- "Lee mis mensajes de [contacto]"
- "Envía mensaje a [contacto] diciendo [texto]"
- "¿Tengo mensajes nuevos?"
- "Llama a [contacto]"
- Parser NLP mejorado con contexto y sinónimos

### FUNCIONALIDAD 10: Notificaciones Inteligentes
- Listener de notificaciones de WhatsApp
- Anuncio automático de mensajes nuevos en voz alta
- Configuración de contactos VIP
- Control de frecuencia de anuncios

### FUNCIONALIDAD 11: Personalización de Accesibilidad
- Velocidad de voz TTS ajustable
- Modo ultra alto contraste
- Tamaño de botones ajustable (80-120dp)
- Temas de color predefinidos

---

### FUNCIONALIDAD 12: Distribución y actualizaciones de la app 🔍

**Estatus:** Fase 1 implementada (10 dic 2026): `scripts/release.sh` publica en Firebase App
Distribution (ver README, "Distribución" y `.claude/docs/DISTRIBUCION.md`, con la experiencia de instalación real y lo pendiente de probar en actualizaciones). Pendiente: Google Play prueba interna cuando haya
más usuarios (evita "ajustes restringidos" y actualiza solo; requiere subir `targetSdk`,
hoy 33), TestFlight para iPhone, reglas definitivas de Firestore y tope/proxy para la clave
de ElevenLabs incluida en el APK.

**Problema:** definir cómo se entrega la app a los usuarios (adultos mayores con poca
experiencia técnica) y, sobre todo, cómo sacar una actualización con el menor esfuerzo
posible para ellos. No hay decisión tomada.

**Contexto:** por ahora no se prevé publicar en las tiendas (ver decisión sobre
`mic_stream` GPL). Hay usuarios en Android (prioridad) y también iPhone.

**Opciones a investigar** (ninguna evaluada todavía)
- Enviar el APK por correo o WhatsApp.
- Descargarlo desde Drive o un enlace propio.
- Una herramienta de distribución con actualizaciones, por ejemplo Firebase App Distribution
  (el proyecto ya usa Firebase).
- Google Play: pruebas internas o cerradas, sin publicar abiertamente.
- iOS: TestFlight o instalación firmada (límites de caducidad y número de dispositivos).
- Aviso de actualización dentro de la propia app.

**Preguntas a resolver**
- ¿Cómo instala el usuario una actualización sin ayuda (o con ayuda mínima de un familiar)?
- ¿Se puede actualizar sin que tenga que activar "instalar apps de orígenes desconocidos"?
- ¿Cómo se firman y versionan los builds para que una actualización reemplace a la anterior
  sin perder datos (contactos recientes, ajustes)?
- ¿Coste y límites de cada opción, y qué implica para la política de privacidad?

### FUNCIONALIDAD 13: Salud y citas médicas 🔍

**Estatus:** Definida a grandes rasgos (12 dic 2026). Es una categoría "paraguas": se irán añadiendo
funcionalidades. Por ahora, 13.0 a 13.3; 13.4 queda anotada para más adelante.

**Decisiones del usuario (12 dic 2026)**
- **Cámara propia** dentro de la app, con avisos de voz sobre la calidad de la imagen (nítida, más cerca, más lejos...). Se descarta la cámara del sistema.
- **Menú: categoría nueva "Salud"** (la 5.ª del menú principal) con estas opciones dentro. No mueve ningún número de los que ya se conocen.
- **Sin internet:** la cámara sigue funcionando y toma la foto. Si es posible, convertir la imagen en palabras sin conexión (ver 13.5); si no, bloquear la función con un aviso claro.

**Contexto:** el adulto mayor va a muchas citas médicas y recibe informes y recetas. También
tiene medicinas compradas hace tiempo y, con baja visión, muchas veces no sabe cuál es el
frasco, la gota, el jarabe o el blister que tiene en la mano. Reutiliza lo ya hecho en
[6.4 Lector de fotos](./FUNCIONALIDAD_6.4_LECTOR_FOTOS.md) (IA que lee y explica una imagen,
preguntas por voz), pero **sacando la foto en el momento** con la cámara, en vez de elegirla de la galería.

**Regla de oro (en todas): solo LEER lo que ya escribió el médico o el fabricante.** Nunca recomendar,
diagnosticar, sugerir dosis ni comparar medicinas. Ante una pregunta médica, la app remite al
médico o al farmacéutico. Un error de lectura aquí puede hacer daño: la app debe preferir decir
"no se lee bien" a adivinar.

#### 13.0 Cámara guiada (módulo propio y reutilizable)

```
Como adulto mayor con baja visión
Quiero que la cámara me ayude a hacer una foto que se lea bien
Para no tener que ver la pantalla ni acertar a la primera
```

- [ ] Pantalla de cámara con **un botón enorme** para disparar y la vista previa a pantalla completa
- [ ] **Avisos de voz en vivo**: "más luz", "mantén el móvil quieto", "acércalo", "aléjalo un poco", "se corta por la derecha", "ya se ve bien" (y un tono o vibración cuando está lista)
- [ ] Disparo manual y, opcionalmente, **automático** cuando la imagen es nítida y el texto cabe entero
- [x] ~~Revisar la foto antes de usarla~~ **Descartado (14 dic 2026, prueba en Android):** quien casi no ve no puede juzgar la foto; se lee directamente y, si no se lee bien, la lectura lo dice. Atrás en la lectura repite la foto
- [ ] Funciona sin internet (los avisos son locales; ver 13.5)
- [ ] Diseñada como **módulo independiente** (recibe "qué se está fotografiando" y devuelve la imagen): reutilizable por otras funcionalidades. Candidatas: leer cartas, facturas, etiquetas de comida o productos de limpieza, el papel de la farmacia, un mando o aparato con botones pequeños.

#### 13.1 Leer informes médicos y recetas con la cámara

```
Como adulto mayor con baja visión
Quiero hacer una foto a un informe o a una receta y que la app me los lea y explique
Para entender lo que me ha dado el médico sin depender de otra persona
```

- [ ] Abrir la cámara guiada (13.0) desde el menú Salud y por voz ("leer informe", "leer receta") y hacer la foto
- [ ] Lectura y explicación como en 6.4: tipo de documento, valores, lo que está fuera de rango (sin diagnosticar), receta: medicamento, dosis y pauta **tal como están escritas**
- [ ] Preguntar por voz sobre lo leído ("¿cada cuántas horas?", "¿cuánto sale el colesterol?")
- [ ] Si no se lee bien, decir **por qué** y cómo arreglarlo: "está borroso, mantén el móvil quieto", "hay poca luz", "se corta por arriba", "está girado"
- [ ] Informes de varias páginas: pedir la siguiente página y unir la lectura

#### 13.2 Leer medicinas (caja, frasco, blister, jarabe, gotas)

```
Como adulto mayor con baja visión
Quiero apuntar la cámara a una medicina y que me diga qué es
Para no confundir una pastilla, un jarabe o unas gotas con otra
```

- [ ] Leer lo impreso: nombre, principio activo, concentración, forma (comprimidos, jarabe, gotas), caducidad, lote si es legible, "para qué sirve" **solo si lo pone en el envase**
- [ ] Blister: leer lo que pone en el reverso (nombre y caducidad suelen estar ahí)
- [ ] Si no es legible: **guiar con la voz** ("gira el frasco", "ponlo de lado", "acércalo", "más luz", "ya se lee"). Nunca inventar un nombre
- [ ] Decir siempre de dónde sale lo que se lee ("en la caja pone...") y terminar con una frase fija: "Confírmalo con tu médico o farmacéutico"
- [ ] Preguntar por voz sobre lo leído ("¿hasta cuándo caduca?"). Las preguntas sobre cuánto tomar se responden **solo con lo que ponga el envase o la receta**, o se remite al médico

#### 13.3 Guardar las fotos de salud en la galería, ordenadas

```
Como adulto mayor (o familiar que ayuda)
Quiero que las fotos de informes, recetas y medicinas se guarden juntas y ordenadas
Para volver a leerlas o enseñárselas al médico
```

- [ ] Guardar la foto hecha en 13.1 / 13.2 en la galería del teléfono, dentro de un **álbum propio** ("Lamb Salud"), con subcarpetas o álbumes por tipo: Informes, Recetas, Medicinas
- [ ] "Leer mis informes" / "leer mis medicinas": abrir directamente ese álbum con el lector de 6.4
- [ ] Preguntar antes de guardar la primera vez (la foto quedaría también en la galería y, si está activada, en Google Fotos)

#### 13.4 (más adelante) Conectar los puntos: de dónde viene cada medicina

Idea del usuario, **sin diseñar todavía**. Relacionar lo que se lee: "esta medicina te la recetó
el doctor X el día Y, en el informe Z". **No es recomendación médica**: solo enlaza lo que ya
dicen los documentos. Implica guardar de forma estructurada (en el teléfono) los datos extraídos de
informes y recetas (médico, fecha, medicamentos), y decidir cómo se corrigen los errores de lectura.
Es lo más delicado en privacidad y fiabilidad de toda la categoría: dejarlo hasta tener 13.1 a 13.3
probadas con usuarios reales.

#### 13.5 Sin internet

- La cámara guiada (13.0) y guardar la foto (13.3) **funcionan sin internet**.
- **Convertir la imagen en palabras sin conexión: es posible, con límites.** Un reconocimiento de
  texto (OCR) que corre en el propio teléfono (Google ML Kit, español incluido, Android e iOS)
  transcribe el texto impreso. **No puede explicar ni interpretar** como la IA (no distingue "valor
  fuera de rango", no contesta preguntas), solo leer en voz alta lo que pone, tal cual.
- Calidad esperable: bien con texto impreso claro (cajas, informes impresos); peor con letra
  estilizada, blísteres con brillo, y **mal con letra manuscrita** (recetas escritas a mano).
- Propuesta para sin internet: leer el texto transcrito con un aviso fijo ("lectura básica sin
  internet, puede haber errores, confírmalo con tu médico o farmacéutico"); no admitir preguntas;
  guardar la foto y **ofrecer explicarla con la IA cuando vuelva la conexión**.
- Si la transcripción sale vacía o con muy poca confianza: decir que no se lee y guiar con la cámara,
  sin inventar nada.
- Bonus: el mismo OCR del teléfono puede alimentar los **avisos en vivo** de la cámara (¿hay texto?,
  ¿está cortado?, ¿se ve demasiado pequeño? → "acércalo"). Así una sola dependencia sirve para guiar y
  para leer sin conexión.
- **Decidido (12 dic 2026): se permite leer también las medicinas sin internet**, siempre con el aviso
  **antes** de leer nada, **cada vez** (no solo la primera). Texto propuesto: *"No tengo internet. Voy a
  leerte solo el texto que reconozco en la foto. Puede que no sea fiable y que falten o sobren palabras.
  Confírmalo con tu médico o farmacéutico."* Después se lee **tal cual salga**, sin completar ni corregir
  lo que no se lee (una palabra dudosa se dice como dudosa, nunca se rellena). Sin preguntas ni
  explicaciones hasta que haya conexión.
- **Cámara:** paquete `camera` (vista previa + disparo) más análisis de los fotogramas de la vista previa:
  nitidez (varianza del Laplaciano), luz (luminancia media) y encuadre/tamaño (OCR en vivo). El aviso
  "acércalo / aléjalo" es la parte menos fiable: depende de que el OCR vea el texto. Hay que afinar los
  umbrales con documentos y envases reales, en distintos teléfonos.
- **Lectura:** se reutiliza `ImageReaderService` y la capa de IA unificada (ADR-001) con indicaciones nuevas (informe, receta, medicina) y una respuesta estructurada `legible: sí/no` + motivo, para poder guiar al usuario.
- **Guardar y ordenar:** `photo_manager` (ya en el proyecto) puede guardar imágenes: en Android en una carpeta propia (`Pictures/Lamb Salud/...`) sin permiso extra desde Android 10; en iOS en álbumes (planos, no anidados: "Lamb Informes", "Lamb Recetas", "Lamb Medicinas"). El lector de 6.4 ya sabe listar álbumes.
- **Sin internet:** la lectura con IA necesita internet. Opción para una segunda fase: texto impreso con reconocimiento en el propio teléfono (ML Kit, sin conexión) como respaldo básico, menos preciso; se podría combinar con el trabajo de "funcionar sin conexión".

#### Riesgos y decisiones de privacidad
- **Seguridad del paciente:** una lectura equivocada de un nombre o una dosis es el peor fallo posible. Mitigaciones previstas: no adivinar, indicar la fuente, repetir si hay duda, aviso fijo de confirmar con el médico/farmacéutico, y pruebas con medicinas reales de varios formatos.
- **Privacidad:** son datos de salud. La foto se envía a la IA (Anthropic), como ya ocurre en 6.4: hay que actualizar la declaración de privacidad y el aviso antes de usarlo con testers. Guardarlas en la galería las expone a otras apps y a la copia en la nube del teléfono: avisar y pedir confirmación.
- **No es un producto sanitario:** la app no da consejo médico. Mantener ese mensaje en la pantalla y en la voz.
- **Coste:** cada foto es una llamada a la IA con imagen (ya medido en 6.4).

#### Preguntas abiertas
- ~~¿Dónde vive en el menú?~~ **Decidido:** categoría nueva "Salud" (la 5.ª), en rosa oscuro `#AD1457` (7:1 con blanco).
- ~~¿Cámara del sistema o propia?~~ **Decidido:** propia, con guía por voz.
- ~~¿Se guardan siempre las fotos, o solo si el usuario lo pide?~~ **Decidido (Claude, 13 dic 2026, a validar):** solo si toca **Guardar**; la primera vez se pide confirmación
- ~~¿Se permite leer medicinas sin internet con OCR?~~ **Decidido:** sí, siempre con el aviso previo de poca fiabilidad (ver 13.5).
- ¿Qué más entra en "Salud y citas": agenda de citas, recordatorio de medicinas, llamar al médico...? (el usuario irá describiéndolas)

#### Estatus 13
- [x] Decisiones de cámara propia y categoría "Salud" (12 dic 2026)
- [x] 13.0 Cámara guiada: avisos de luz, brillo, movimiento y nitidez, linterna, revisar la foto (13 dic 2026). Pendiente: avisos de encuadre (con el OCR de 13.5), disparo automático y afinar umbrales en el teléfono
- [x] 13.1 Informes y recetas con IA y preguntas (13 dic 2026). Pendiente: varias páginas
- [x] 13.2 Medicinas con IA y preguntas (13 dic 2026)
- Ver [FUNCIONALIDAD_13_SALUD.md](./FUNCIONALIDAD_13_SALUD.md)
- [x] 13.3 Guardar y ordenar: botón Guardar con aviso la primera vez, álbumes Lamb Informes / Recetas / Medicinas, 5 → 3 Mis fotos de salud (13 dic 2026)
- [x] 13.5 Sin internet: OCR en el teléfono con aviso previo cada vez, "Leer con internet" al volver la conexión, y avisos de encuadre en vivo (13 dic 2026)
- [ ] 13.4 Conectar los puntos (más adelante)

### FUNCIONALIDAD 14: Avisar de los chats de WhatsApp sin leer 🔍

**Estatus:** Implementada la opción B y **verificada con una cuenta real** (14 dic 2026, un chat sin leer). Falta probar
varios chats, grupos, más de 5 y el desplazamiento. Ver [casos de prueba](./manual-test-cases/FUNCIONALIDAD_14_CHATS_SIN_LEER.md). Hecho: menú 3 → 3
y voz, avisos antes y después, **todos los chats sin leer sin filtrar por día** (decidido en el backlog y corregido el 15 dic 2026), máximo 5 nombres, errores, volcado de diagnóstico con textos tapados.
Pendiente: ajustar la lectura de las filas al resultado real, y el paso de WhatsApp de "Ponme al día" (16 completa).

```
Como adulto mayor con baja visión que está en muchos grupos y chats
Quiero decir "dime los mensajes sin leer de hoy" y que la app me diga de qué chats o grupos son
Para no dejar sin contestar a nadie porque su mensaje quedó enterrado abajo en la lista
```

**Qué pide el usuario:** que la app diga **quién o qué grupo** tiene mensajes sin leer hoy, **sin leer el
contenido de los mensajes** (solo nombres de contactos y grupos). Por voz y por botón.

**Hecho clave:** WhatsApp no ofrece ninguna API para cuentas personales. La API oficial (WhatsApp Business
Platform) es para empresas, y las librerías no oficiales (tipo WhatsApp Web) incumplen sus condiciones y
pueden bloquear el número: **descartadas**. Quedan dos caminos legítimos en Android, que se complementan:

#### Opción A: Escuchar las notificaciones de WhatsApp (`NotificationListenerService`)
La app, con el permiso "Acceso a notificaciones", ve las notificaciones de `com.whatsapp`: el título
trae el contacto o el grupo. Se lleva un **registro local** de los chats con avisos pendientes.
- **Cómo se lleva la cuenta:** WhatsApp muestra **una notificación por chat** (cada mensaje nuevo actualiza la
  misma). La app **copia cada una a su propia lista** al aparecer ("María, 3 avisos, 10:40"); la anotación
  sigue aunque la notificación desaparezca de la pantalla.
- **Cómo sabe si ya se leyó (HIPÓTESIS A VERIFICAR):** si WhatsApp retira su propia notificación
  (`REASON_APP_CANCEL`) se podría dar por leído ese chat. Si el usuario solo **desliza** la notificación
  (`REASON_CANCEL`) **no** se da por leído. **Ojo:** esto solo vale si WhatsApp retira únicamente la
  notificación del chat que se abre. Si al abrir la aplicación retira **todas** (según versión/teléfono),
  no se puede saber cuáles se leyeron. **Primer experimento al implementar:** con mensajes reales de varios
  chats, mirar con `adb shell dumpsys notification` qué se retira al abrir WhatsApp y al abrir un chat.
- **Plan si el criterio no es fiable (diseño robusto):** (1) chat abierto desde lamb ("abrir chat María"):
  se sabe con certeza; (2) chat abierto desde WhatsApp: el servicio de accesibilidad puede leer solo el
  **título** de la pantalla de conversación y marcarlo como leído; (3) la opción B (filtro "No leídos")
  sirve para **reconciliar** el registro con la lista real; (4) decir "hoy te escribieron..." en vez de
  "sin leer", y permitir "ya los vi" para vaciar la lista.
- **Ventajas:** robusta (API oficial de Android, no depende del aspecto de WhatsApp), instantánea,
  **funciona sin internet** (todo es local), no lee el contenido: solo se guardan nombre, número de avisos y hora.
- **Límites:** (1) **los chats silenciados no generan notificación**, y muchos grupos se silencian, así que
  no aparecerían; (2) no sabe nada de lo que llegó antes de activar el permiso o con la app cerrada por el
  sistema; (3) si el usuario desactivó las notificaciones de WhatsApp, no ve nada; (4) los fabricantes
  (Samsung, Xiaomi...) pueden matar el servicio: hay que pedir la excepción de batería (ya se pide en
  "Estado del teléfono").

#### Opción B: Leer la lista de chats con el servicio de accesibilidad (ya lo usamos)
Al pedirlo, la app abre WhatsApp, pulsa el filtro **"No leídos"** que incluye WhatsApp en la lista de chats,
lee los nombres y el número de mensajes de cada fila, y vuelve atrás. Las filas muestran la hora, así que se
puede quedar solo con las de **hoy**.
- **Ventajas:** ve **todos** los chats con mensajes sin leer, **incluidos los silenciados**; el dato es el
  real que muestra WhatsApp.
- **Límites:** frágil (depende de la pantalla de WhatsApp y de su idioma; cada actualización puede romperlo,
  como ya avisan las reglas de automatización de WhatsApp del proyecto); tarda unos segundos y la pantalla
  de WhatsApp se ve mientras lo hace; el teléfono debe estar desbloqueado; lee contenido de otra app
  (limitarlo a nombres, solo cuando el usuario lo pide, como ya se hace con el reinicio de datos móviles).
- Verificar cómo se llama el filtro en cada idioma y versión de WhatsApp.

#### Decisión del usuario (13 dic 2026): ir directamente por la opción B
Razón: la opción A obliga a reconciliar con la lista real de WhatsApp (por no poder saber qué chats
se leyeron al desaparecer las notificaciones), así que se salta y se implementa la B, que lee la fuente
real. La A queda descartada salvo que más adelante se quiera un aviso en segundo plano.

**¿Hay un enlace directo (deep link) a "No leídos" o a los mensajes de un día? No.** Según la
documentación oficial de WhatsApp (búsqueda del 13 dic 2026), solo existen: `https://wa.me/<número>`
(con `?text=` para rellenar un mensaje), `whatsapp://send` y `whatsapp://app` (abrir la aplicación).
No hay enlace documentado para abrir la lista filtrada por no leídos, ni por fecha. Por tanto: abrir
WhatsApp con `whatsapp://app` (o el intent de lanzamiento) y **pulsar el filtro "No leídos" con el servicio
de accesibilidad**. Para "de hoy": la lista no tiene filtro por fecha; las filas van ordenadas por reciente
y muestran la hora ("10:23") o "Ayer", así que se lee de arriba abajo y se **para** en la primera fila que
no sea de hoy. Fuentes: [Cómo usar click to chat](https://faq.whatsapp.com/5913398998672934),
[Cómo enlazar a WhatsApp desde otra app](https://faq.whatsapp.com/425247423114725/?cms_platform=iphone),
[Integrar WhatsApp en Android](https://whatsapp.com/faq/android/28000012).
No se usan actividades internas de WhatsApp (no documentadas, pueden cambiar sin aviso).

#### Recomendación (anterior, superada por la decisión de arriba)
**Por fases:** primero A (rápida y sólida, cubre los chats importantes y funciona offline), y B solo como
"completar con los silenciados" si en las pruebas se echan en falta. Con A sola ya se resuelve el caso
"me escribieron varias personas a la vez y se enterró": todo lo que sonó queda apuntado.

#### Qué se puede y qué no
- **Sí:** "dime los mensajes sin leer" → *"Tienes mensajes sin leer de María, de Juan y del grupo Familia."*
  (con la cuenta si se pide: "María, 3 mensajes"). Abrir el chat de uno por voz con lo que ya existe
  ("abrir chat María").
- **De hoy:** el registro de A guarda la hora; se filtra por el día. B lo saca de la hora de cada fila.
- **No fiable / no posible:** **"mensajes por contestar"** (leídos pero sin responder). WhatsApp no lo
  expone y la app no puede saber si se respondió. Solo se puede ofrecer "sin leer", y un recordatorio
  si el usuario marca el chat como no leído desde WhatsApp.
- **Avisar sin que se pida** (que la app diga sola "tienes mensajes de...") tiene sentido como opción
  (p. ej. al abrir lamb, o un recordatorio a una hora fija), pero es una decisión de molestia/batería:
  dejarla para después de probar la versión por voz.

#### Versión 1 acordada (13 dic 2026): los 5 primeros chats no leídos
Sin restricción por día: la de "hoy" era una simplificación que complicaba sin aportar. Se leen los
**primeros 5 chats no leídos** de la lista (los más recientes), sean de hoy, de ayer o de antes. Si
sale barato, la voz puede añadir el día que muestra la fila ("María, de hoy"; "Juan, de ayer"). El
número (5) debe ser un valor configurable en un solo sitio, por si se quiere subir a 10.

Mismo patrón que el reinicio de datos móviles (lo que se avisa y cuándo):
1. **Antes de empezar**, por voz: *"Voy a mirar tus mensajes sin leer en WhatsApp. No toques ni cierres
   el teléfono: tarda unos segundos."*
2. La app abre WhatsApp, pulsa "No leídos", lee los nombres y vuelve atrás (WhatsApp queda como estaba).
3. **Al terminar**, por voz: *"Listo. Tienes mensajes sin leer de María, Juan y el grupo Familia."* (solo
   nombres, nunca el contenido). Si no hay: *"No tienes mensajes sin leer."* Si hay más de 5: *"...y hay
   más. Te he dicho los 5 más recientes."*
4. Si algo falla (WhatsApp no instalado, no se encuentra el filtro, sin accesibilidad, teléfono bloqueado):
   mensaje claro y pedir ayuda a un familiar, como en el reinicio de datos.

#### Criterios de aceptación (borrador)
- [ ] Comando de voz ("dime los mensajes sin leer", "qué chats tengo sin leer") y botón en el menú de WhatsApp (3 → 3). Lo entiende el parser local
- [ ] Aviso hablado **antes** (no tocar el teléfono) y **al terminar** (los chats), como en el reinicio de datos móviles
- [ ] Lee los **5 primeros** chats no leídos (valor configurable); dice solo nombres de contactos y grupos
- [ ] Deja WhatsApp como estaba: quita el filtro "No leídos" y vuelve a la pantalla anterior
- [ ] No se queda colgado: tiempo máximo y mensaje de error claro
- [ ] Sin servicio de accesibilidad: lo explica y remite a quien ayuda (como en el reinicio)
- [ ] Funciona sin internet (todo es local) y queda en el registro de comandos de voz
- [ ] Declaración de privacidad actualizada: la app lee la lista de chats de WhatsApp cuando el usuario lo pide, solo nombres, sin guardar nada
- [ ] Pruebas con WhatsApp real: chats individuales, grupos, silenciados, lista vacía, nombre del filtro en español e inglés, fotos de perfil, chats fijados

#### Riesgos y preguntas abiertas
- Android 13+ aplica "ajustes restringidos" también al acceso a notificaciones en apps instaladas desde un archivo: el mismo paso extra que ya se explica para la accesibilidad.
- Los **grupos silenciados** son justo los que más se entierran: si son importantes para el usuario, hace falta la opción B.
- ¿Se quiere que los mensajes de ciertos contactos (familia) tengan prioridad al decirlos?
- ~~¿Basta con "de hoy" o también "de los últimos días"?~~ **Decidido:** los 5 más recientes, sin filtro por día.
- Con el filtro "No leídos" de WhatsApp, ¿los chats **fijados** salen siempre arriba aunque sean antiguos? Comprobar con WhatsApp real; puede alterar "los 5 más recientes".
- iPhone: **no es posible** (iOS no deja leer notificaciones de otras apps ni su pantalla).

#### Estatus 14
- [ ] Decidir A sola o A + B
- [ ] Implementación A (notificaciones)
- [ ] Implementación B (lista de chats con accesibilidad), si hace falta
- [ ] Declaración de privacidad y "Estado del teléfono"
- [ ] Pruebas con WhatsApp real (individuales, grupos, silenciados)

### FUNCIONALIDAD 15: Buscar en YouTube por voz 🔍

**Estatus:** Idea acotada, sin implementar (anotada el 13 dic 2026).

```
Como adulto mayor con baja visión
Quiero decir lo que quiero ver y que se abra YouTube con esa búsqueda ya hecha
Para no tener que escribir con un teclado que no veo bien
```

**Qué pide el usuario:** usar el reconocimiento de voz para armar el texto de búsqueda y **abrir YouTube con
esa búsqueda**. Después el usuario hace scroll y elige el vídeo él mismo (o el primero).

#### Flujo propuesto (versión 1)
1. Comando de voz con la frase dentro: *"busca en YouTube recetas de arepas"* (lo entiende el parser local:
   lo que va después de "busca en YouTube" es la búsqueda). O botón del menú: la app pregunta *"¿Qué quieres
   buscar en YouTube?"*, el usuario mantiene el botón de voz y lo dice.
2. La voz repite lo entendido y abre: *"Buscando en YouTube: recetas de arepas."* El texto también queda
   visible en grande. Quitar la puntuación que añade la transcripción (como ya se hace con los nombres de contactos).
3. Se abre la aplicación de YouTube con los resultados. Si no está instalada, se abre en el navegador.
4. Sin internet: *"Para buscar en YouTube necesitas internet."* (la voz sí funciona sin conexión, YouTube no).

#### Cómo se abre YouTube con la búsqueda (a verificar en el teléfono)
No hay documentación oficial de YouTube para esto. Candidatos, de más a menos preferible:
- **Enlace web** `https://www.youtube.com/results?search_query=<texto codificado>` con `ACTION_VIEW`: el sistema
  lo entrega a la app de YouTube si está instalada, y si no, al navegador. Es lo más estable y sirve también en iPhone.
- **Intent de búsqueda** (`ACTION_SEARCH`, paquete `com.google.android.youtube`, extra `query`): lo citan
  foros antiguos ([ejemplo](https://www.b4x.com/android/forum/threads/solved-launch-youtube-search-with-my-string.44049/)),
  sin confirmación para versiones actuales.
- Primer paso al implementar: probar el enlace web con `adb shell am start -a android.intent.action.VIEW -d "<enlace>"`
  en el Samsung y comprobar que abre la app de YouTube y no el navegador.
- Declarar el paquete de YouTube en `<queries>` del manifiesto (Android 11+) si se quiere saber si está instalado.

#### Lo que no se puede o complica
- **Elegir un vídeo desde lamb:** la YouTube API oficial permite buscar, pero requiere una clave y cuota, y
  reproducir dentro de lamb añade mucho trabajo y condiciones. Para la versión 1: abrir YouTube y que elija el usuario.
- **El usuario con baja visión no ve bien los resultados** (miniaturas y títulos pequeños). Ideas para una
  segunda fase, mismo patrón que "mensajes sin leer de WhatsApp": que el servicio de accesibilidad **lea en
  voz alta los títulos de los primeros resultados** ("Uno: ..., Dos: ...") y el usuario diga "pon el 2"; o
  "pon el primero" pulsando el primer resultado. Es frágil (depende de la pantalla de YouTube) y requiere
  decidir si se quiere.
- **Volver a lamb:** una vez en YouTube, se vuelve con el botón de atrás o inicio del teléfono. Hay que
  decidir si basta o si hace falta ayuda.
- **Mala transcripción:** una búsqueda mal oída da resultados raros. Por eso la voz repite lo que entendió y se ve en pantalla.

#### Criterios de aceptación (borrador)
- [ ] Comando de voz "busca en YouTube ..." y variantes ("pon en YouTube ...", "busca vídeos de ...") en el parser local
- [ ] Botón en el menú que pregunta qué buscar y usa la voz para dictar la búsqueda
- [ ] La voz repite la búsqueda antes de abrir y se muestra en pantalla
- [ ] Abre la app de YouTube con los resultados; si no está instalada, abre el navegador
- [ ] Sin internet: aviso claro, sin abrir nada
- [ ] Búsqueda vacía o "cancela": no abre nada
- [ ] Queda en el registro de comandos de voz (con el texto de búsqueda y si se abrió bien)
- [ ] Declaración de privacidad: lo que se busca se envía a YouTube/Google al abrirse (no lo guarda lamb)
- [ ] Pruebas con TalkBack; con frases largas, con tildes y con búsquedas vacías

#### Preguntas abiertas
- ~~¿Dónde va en el menú?~~ **Decidido (13 dic 2026): dentro de Asistencia** (categoría 1). Hoy Asistencia tiene
  1 compartir pantalla, 2 tutorial y 3 leer mis fotos; la propuesta es añadirla **al final** (hoy **1 → 5**, tras "Ponme al día"), para no
  mover los números que ya se conocen. Cambiarlo es una línea en `lib/models/home_menu.dart`.
- ~~¿Solo YouTube, o más apps?~~ **Decidido: se incluirán más aplicaciones más adelante** (música, vídeo, etc.).
  Por eso la versión 1 debe construirse como algo genérico y no solo para YouTube: ver abajo.
- ¿Segunda fase: leer los resultados y elegir por voz?

#### Diseño pensado para más apps ("dime qué quieres y lo abro")
- Una lista de **destinos de búsqueda** (YouTube primero) con: nombre que se dice ("YouTube"), paquete de la
  app, plantilla del enlace de búsqueda, mensaje de voz y qué hacer si no está instalada. Añadir una app
  nueva sería añadir una entrada, igual que el menú y el parser se alimentan de una sola fuente.
- Comando general "busca en <app> <texto>" que reconoce el nombre de la app dentro de la lista, más el atajo
  del botón del menú de cada app que se quiera destacar.
- Cada app nueva se verifica por separado (su enlace de búsqueda y su comportamiento cambian), y puede añadir
  su propia pantalla de ayuda o frase en la declaración de privacidad.

#### Estatus 15
- [ ] Verificar el enlace de búsqueda en el teléfono (**pendiente**: implementado con `https://www.youtube.com/results?search_query=` y `url_launcher`; falta comprobar que abre la app y no el navegador)
- [x] Decisiones: dentro de Asistencia (al final: 1 → 5) y diseño para más apps (13 dic 2026)
- [x] Comando de voz y botón (implementado el 13 dic 2026)
- [ ] Declaración de privacidad
- [ ] Segunda fase (leer resultados), si se decide
- [ ] Más apps (música, etc.), cuando se decida

### FUNCIONALIDAD 16: "Buenos días" / empezar el día 🔍

**Estatus:** Idea definida, sin implementar (anotada el 13 dic 2026). Depende de la 14 para el paso de WhatsApp.

```
Como adulto mayor con baja visión
Quiero decir "buenos días" y que la app me ponga al día de una vez
Para empezar el día sabiendo la hora, la fecha y quién me ha escrito, sin tener que pedir cada cosa
```

**Qué pide el usuario:** un comando que **encadena varias cosas**, de lo más sencillo a lo más complejo.

#### Secuencia
1. **Saludo y hora:** *"Buenos días. Son las 8 y 30 de la mañana."* (comando de hora que ya existe)
2. **Fecha:** *"Hoy es sábado 13 de diciembre."* (comando de fecha que ya existe)
3. **WhatsApp:** abrir WhatsApp y obtener los **chats sin leer** (solo nombres, los 5 primeros;
   [funcionalidad 14](#)) y decirlos.
4. **Mientras se hace el paso 3**, para no dejar silencio: la hora y la fecha ya recogidas se dicen **durante**
   la lectura de WhatsApp. Así el usuario no espera en blanco.
5. **Al terminar:** *"¿Qué quieres hacer?"* y la app queda lista para cualquier comando (ver abajo).

#### Cómo encaja el orden con lo que ya hacemos
Como el paso 3 usa el servicio de accesibilidad y pide "no toques el teléfono", el guion sería:
- *"Buenos días. Voy a mirar tus mensajes de WhatsApp: no toques el teléfono, tarda unos segundos."* (aviso
  **antes** de empezar, igual que en el reinicio de datos móviles)
- Arranca la lectura de WhatsApp en segundo plano y **a la vez** la voz dice hora y fecha.
- Al terminar ambas: *"Tienes mensajes sin leer de María, Juan y el grupo Familia."* (o "no tienes mensajes sin leer").
- *"¿Qué quieres hacer? Mantén el botón para hablar."*

Detalle: la voz del teléfono y el servicio de accesibilidad pueden trabajar a la vez (ya ocurre con el reinicio
de datos). Lo que hay que cuidar es que **la voz no se pise** con los avisos del propio servicio.

#### Después: "ofrecerle cualquier comando"
- Lo normal en la app es **mantener pulsado** el botón de voz (evita activaciones accidentales). Propuesta
  v1: terminar con "mantén el botón para decir lo que necesitas" y mostrar el menú.
- Opción para valorar después: **escuchar automáticamente** unos segundos tras terminar la rutina, sin pulsar
  nada (más cómodo para baja visión, pero puede captar ruido y la TV de fondo: decidir con pruebas).

#### Detalles a resolver
- **"Buenos días" hoy se rechaza como "conversación"**: el parser lo trata como saludo sin objetivo
  (`_greetingKeywords`: *buenos días, buenas tardes, buenas noches, buen día*) y dice "no puedo mantener
  conversaciones". Hay que hacer que el comando de empezar el día tenga **prioridad** sobre el saludo
  (dejando "hola" y "buenas tardes/noches" como están, o decidiendo si "buenas tardes" también lanza la
  rutina). Frases: "buenos días", "buen día", "empezar el día", "comenzar el día", "ponme al día".
- **Interrumpir:** si el usuario pulsa el botón de voz o dice "cancelar" en medio, se corta la voz y se cancela
  la lectura de WhatsApp (y se vuelve a la pantalla de lamb sin dejar WhatsApp abierto).
- **Si un paso falla** (sin accesibilidad, WhatsApp no instalado, teléfono bloqueado, WhatsApp sin el filtro):
  decir una frase corta y **seguir con lo demás**; la rutina nunca debe quedarse a medias en silencio.
- **Sin internet:** todo es local, funciona igual (hora, fecha y WhatsApp no necesitan red).
- **Duración:** que la rutina no sea larga. Medirla con un usuario real; cada paso se puede acortar o saltar.

#### Pensado para crecer
La rutina se define como **una lista de pasos** (hora, fecha, WhatsApp...), igual que el menú es una sola
fuente. Pasos candidatos más adelante, **uno a uno y a decisión del usuario**:
- **Batería**, solo si es baja ("tienes un 15 % de batería, conéctalo").
- **Estado de la red** ("no tienes internet": se puede ofrecer reiniciar los datos).
- **Medicinas y citas** de la categoría Salud (recordatorios; funcionalidad 13).
- Quién ayuda podría **activar o apagar pasos** y cambiar el orden desde "Estado del teléfono".

#### Criterios de aceptación (borrador)
- [ ] Comando de voz "ponme al día" (alias: buenos días, buen día, empezar/comenzar el día, resumen del día) y botón en **Asistencia, 1 → 1**
- [ ] Dice la hora y la fecha (con los mismos textos de los comandos existentes)
- [ ] Aviso hablado **antes** del paso de WhatsApp (no tocar el teléfono) y resultado **al terminar**
- [ ] La hora y la fecha se dicen **mientras** WhatsApp se está leyendo (sin silencios largos)
- [ ] Termina invitando a decir un comando (sin escucha automática: se vuelve a pulsar el botón de voz)
- [ ] "Buenos días" ya **no** se rechaza como conversación; "hola", "buenas tardes/noches" responden enseñando "ponme al día"
- [ ] La rutina se comprueba **antes** que hora/fecha en el parser (sin chocar con la palabra "hora")
- [ ] Cancelable (botón de voz o "cancelar") sin dejar WhatsApp abierto
- [ ] Si falla un paso, lo dice y continúa
- [ ] Queda en el registro de comandos de voz
- [ ] Sin la funcionalidad 14 todavía: la v1 puede ir solo con hora y fecha y añadir WhatsApp después

#### Decisiones (13 dic 2026)
- **Botón en el menú de Asistencia, en primer lugar (1 → 1).** Consecuencia: los demás bajan un número
  (compartir pantalla 1 → 2, tutorial 1 → 3, leer mis fotos 1 → 4, y buscar en YouTube 1 → 5). Hay que
  avisar a quien ya conozca los números y actualizar la tabla de [FUNCIONALIDAD_3.1](./FUNCIONALIDAD_3.1_MENU_PRINCIPAL.md).
- **El comando no debe depender de la hora del día.** Nombre estándar propuesto: **"Ponme al día"**
  (botón y frase principal). Alias: "buenos días", "buen día", "empezar el día", "comenzar el día",
  "resumen del día", "qué hay de nuevo". "Buenos días" **no está prohibido**: solo hoy cae en el rechazo de
  conversación; se le da prioridad para que lance la rutina.
- **"Buenas tardes" / "buenas noches" / "hola"** siguen como saludo amable que no ejecuta nada, pero la
  respuesta enseña la frase: *"Hola. Si quieres que te ponga al día, di: ponme al día."*
- Cuidado al escribir el parser: el comando de hora se activa con **cualquier frase que contenga "hora"**
  (incluso "aHORA"), y el de fecha con "fecha". La frase de la rutina no debe contener esas palabras y debe
  comprobarse **antes** que los comandos de sistema (como el reinicio de datos móviles).

- **La app no pregunta sola** "¿quieres que te ponga al día?" al abrirse. Descartado por ahora; se
  reconsiderará solo si más adelante interesa.
- **El final de la rutina es como el de cualquier comando:** deja la pregunta abierta (*"¿Qué quieres
  hacer?"*) y, si el usuario quiere otro comando, vuelve a **mantener pulsado** el botón de voz. Sin
  escucha automática.

#### Preguntas abiertas
- Ninguna por ahora.

#### Estatus 16
- [x] Paso hora + fecha + saludo (v1) — implementado el 13 dic 2026 (PR "Ponme al día")
- [ ] Paso WhatsApp (depende de la funcionalidad 14)
- [ ] "Buenos días" con prioridad sobre el saludo rechazado
- [ ] Pasos futuros (batería, red, salud): a decidir cuando se pidan

---

## RIESGOS Y MITIGACIONES

### Riesgo 1: WebRTC más complejo de lo estimado (Probabilidad: Media, Impacto: Crítico)
**Señales de alerta:**
- No se logra establecer conexión P2P después de 1 semana de desarrollo
- Latencia >5 segundos consistentemente
- Errores de signaling no resueltos

**Mitigación:**
- Estudiar código de RustDesk como referencia (repositorio clonado)
- Semana 3 dedicada exclusivamente a WebRTC (sin multitasking)
- Plan B: Integrar RustDesk como app separada si desarrollo custom falla
- Buffer de 1 semana en cronograma (semana 6)

### Riesgo 2: Usuario no puede completar tutorial de permisos (Probabilidad: Alta, Impacto: Alto)
**Señales de alerta:**
- En testing, usuario se confunde en pantallas de configuración Android
- Usuario rechaza permisos por miedo/desconfianza

**Mitigación:**
- Tutorial con capturas de pantalla reales (no genéricas)
- Botón "Ayuda remota" en cada paso del tutorial
- Familiar puede configurar permisos mediante control remoto
- Video tutorial corto (TikTok/YouTube) como material complementario

### Riesgo 3: Límites de ElevenLabs excedidos (Probabilidad: Media, Impacto: Medio)
**Señales de alerta:**
- Errores 429 frecuentes en logs
- Usuario reporta que comandos de voz dejaron de funcionar

**Mitigación:**
- Fallback automático a Android SpeechRecognizer (ya implementado en diseño)
- Monitorear dashboard de ElevenLabs semanalmente
- Optimizar uso: solo comandos críticos usan ElevenLabs, resto usa SpeechRecognizer

### Riesgo 4: Rechazo en Google Play por AccessibilityService (Probabilidad: Baja, Impacto: Crítico)
**Señales de alerta:**
- App rechazada en primera submission
- Google solicita evidencia de uso legítimo

**Mitigación:**
- Video demo profesional mostrando uso real (adulto mayor + familiar)
- Declaración de privacidad detallada desde día 1
- Seguir exactamente políticas de Google Play (documentación leída)
- Plan B: Distribución directa de APK vía web (menor alcance)

---

## FUNCIONALIDAD 2.1: Cliente WebRTC para Control Remoto (App del Familiar)

### Fecha de planeación: 08 Enero 2026
### Prioridad: **P0 (Crítica - Requerida para completar MVP)**
### Estatus: Por iniciar

---

### Contexto

Durante las pruebas de la Funcionalidad 2 (TC-HP-001 a TC-HP-008), se validó exitosamente el lado del **host/servidor** (adulto mayor). Sin embargo, **no es posible probar la conexión WebRTC completa** sin el lado del **cliente** (familiar que se conecta).

La Funcionalidad 2.1 es **fundamental para el MVP** porque:
- ✅ Sin cliente, no podemos validar que WebRTC funciona end-to-end
- ✅ No podemos probar estados críticos: `connecting`, `connected`
- ✅ No podemos validar la transmisión de pantalla real
- ✅ No podemos probar el control táctil remoto
- ✅ No hay forma de hacer pruebas completas con usuarios reales

**Decisión:** Priorizar desarrollo del cliente inmediatamente después de validar el host.

---

### Historia de Usuario

```
Como familiar de una persona con baja visión
Quiero conectarme al dispositivo de mi familiar ingresando un código de 6 dígitos
Para poder ver su pantalla en tiempo real y ayudarle tocando elementos que él necesita activar
```

---

### Alcance del Cliente MVP

#### **Plataforma Inicial: Web App (PWA)**
**Justificación:**
- ✅ Desarrollo más rápido que app nativa (1 semana vs 2-3 semanas)
- ✅ No requiere instalación (el familiar solo abre un link)
- ✅ Funciona en cualquier dispositivo (Android, iOS, PC, Mac)
- ✅ Usa `flutter_webrtc` que ya soporta web
- ✅ Permite testing inmediato sin compilaciones

**Plan futuro:** App nativa Android/iOS en v2.2 (post-MVP)

---

### Criterios de Aceptación Funcional

#### **Pantalla 1: Ingresar Código de Sesión**
- [ ] Input numérico para código de 6 dígitos
- [ ] Botón "Conectar" grande y visible
- [ ] Validación: solo acepta 6 dígitos numéricos (2-9, sin 0/1)
- [ ] Mensaje de error claro si código inválido
- [ ] Loading indicator mientras se conecta

#### **Pantalla 2: Visualización de Pantalla Remota**
- [ ] Stream de video de la pantalla del adulto mayor se muestra en tiempo real
- [ ] Video ocupa toda la pantalla (fullscreen) o es maximizable
- [ ] Latencia < 2 segundos en WiFi
- [ ] Controles de sesión visibles: "Desconectar", "Pantalla completa"
- [ ] Indicador de estado de conexión: "Conectando...", "Conectado", "Desconectado"

#### **Funcionalidad de Control Táctil (MVP Básico)**
- [ ] Al tocar en la pantalla del cliente, se simula un tap en el dispositivo del host
- [ ] Coordenadas se escalan correctamente (resolución cliente → resolución host)
- [ ] Feedback visual: círculo temporal donde se tocó
- [ ] **Limitación MVP:** Solo taps simples (no gestos complejos, no scroll, no pinch-to-zoom)

#### **Manejo de Desconexión**
- [ ] Si host termina la sesión, cliente recibe notificación y vuelve a pantalla inicial
- [ ] Si conexión se pierde, muestra mensaje: "Conexión perdida. Reconectando..."
- [ ] Intenta reconectar automáticamente 3 veces antes de fallar
- [ ] Botón "Volver a intentar" si reconexión falla

---

### Criterios de Aceptación Técnico

#### **Stack Técnico**
- [ ] **Frontend:** Flutter Web (compile con `flutter build web`)
- [ ] **WebRTC:** `flutter_webrtc` v0.9.48+ (mismo que host)
- [ ] **Signaling:** Firebase Firestore (mismo backend que host)
- [ ] **Hosting:** Firebase Hosting (deploy con `firebase deploy`)
- [ ] **URL:** `https://lamb-remote.web.app` o similar

#### **Arquitectura**
```
lib/
├── main_web.dart                    # Entry point para web
├── screens/
│   ├── client_connect_screen.dart   # Pantalla 1: Ingresar código
│   └── client_viewer_screen.dart    # Pantalla 2: Ver pantalla remota
├── services/
│   └── webrtc_client_service.dart   # Cliente WebRTC
└── providers/
    └── remote_viewer_provider.dart  # State management del cliente
```

#### **Flujo de Conexión WebRTC**

**Cliente:**
1. Usuario ingresa código de 6 dígitos
2. Cliente busca sesión en Firestore: `remote_sessions/{sessionCode}`
3. Si existe y `status == 'waiting'`, obtiene el `offer` SDP del host
4. Cliente crea `RTCPeerConnection`
5. Cliente setea el `offer` como remote description
6. Cliente crea `answer` SDP
7. Cliente guarda `answer` en Firestore: `remote_sessions/{sessionCode}/answer`
8. Cliente escucha ICE candidates del host y los agrega
9. WebRTC establece conexión P2P
10. Cliente recibe el stream de video y lo renderiza

**Signaling (Firestore):**
```
remote_sessions/{sessionCode}/
  ├── offer: String (SDP del host)
  ├── answer: String (SDP del cliente)
  ├── status: 'waiting' | 'connecting' | 'connected' | 'ended'
  ├── hostIceCandidates: Array<IceCandidate>
  ├── clientIceCandidates: Array<IceCandidate>
  └── lastActivity: Timestamp
```

#### **Comunicación de Control Táctil**

**Canal de datos WebRTC:**
```dart
// Host crea data channel
RTCDataChannel dataChannel = await peerConnection.createDataChannel(
  'control',
  RTCDataChannelInit(),
);

// Cliente envía eventos táctiles
dataChannel.send(json.encode({
  'type': 'tap',
  'x': normalizedX,  // 0.0 - 1.0
  'y': normalizedY,  // 0.0 - 1.0
  'timestamp': DateTime.now().millisecondsSinceEpoch,
}));
```

**Host recibe y ejecuta:**
- Escala coordenadas normalizadas a píxeles de pantalla del host
- Usa `AccessibilityService.simulateTap()` (Kotlin) para simular el tap

---

### Casos de Uso Críticos (Testing)

#### **TC-CLIENT-001: Conectar con código válido (P0)**
**Pasos:**
1. Host inicia sesión remota (código: 234567)
2. Cliente abre web app
3. Cliente ingresa: 234567
4. Cliente presiona "Conectar"

**Resultado esperado:**
- ✅ Cliente muestra "Conectando..."
- ✅ En 5-10 segundos, aparece pantalla del host
- ✅ Host ve estado cambiar a "Conectado"
- ✅ Cliente puede ver la pantalla en tiempo real

#### **TC-CLIENT-002: Código inválido (P0)**
**Pasos:**
1. Cliente ingresa código que no existe: 999999
2. Cliente presiona "Conectar"

**Resultado esperado:**
- ✅ Mensaje de error: "Código de sesión no encontrado o expirado"
- ✅ Vuelve a pantalla de ingreso de código

#### **TC-CLIENT-003: Control táctil básico (P0)**
**Pasos:**
1. Cliente conectado exitosamente
2. Cliente toca en el botón "WhatsApp" visible en la pantalla del host
3. Observar dispositivo del host

**Resultado esperado:**
- ✅ En el host, el botón "WhatsApp" se presiona (animación de tap)
- ✅ Acción correspondiente se ejecuta (ej: abre WhatsApp)
- ✅ Feedback visual en cliente: círculo breve donde se tocó

#### **TC-CLIENT-004: Desconexión del host (P1)**
**Pasos:**
1. Cliente conectado
2. Host presiona "Terminar Sesión"

**Resultado esperado:**
- ✅ Video desaparece en cliente
- ✅ Mensaje: "El host terminó la sesión"
- ✅ Botón "Volver" para regresar a pantalla inicial

---

### Estimación de Esfuerzo

| Tarea | Esfuerzo | Prioridad |
|-------|----------|-----------|
| Setup Flutter Web + Firebase Hosting | 2-3 horas | P0 |
| Pantalla de ingreso de código | 3-4 horas | P0 |
| WebRTC Client Service (conexión) | 6-8 horas | P0 |
| Pantalla de visualización de stream | 4-5 horas | P0 |
| Data channel para control táctil | 5-6 horas | P0 |
| Host: Recibir y ejecutar taps remotos | 4-5 horas | P0 |
| Manejo de errores y reconexión | 3-4 horas | P0 |
| Testing end-to-end | 4-5 horas | P0 |
| **TOTAL** | **31-40 horas** | **~1 semana** |

---

### Dependencias

**Ya completado:**
- ✅ Host (servidor) implementado y funcionando
- ✅ Firebase Firestore configurado
- ✅ Signaling con `offer` ya funciona

**Pendiente:**
- [ ] `AccessibilityService` en host debe soportar taps remotos
- [ ] Firebase Hosting configurado para web app
- [ ] Permisos de Firestore ajustados para permitir escritura de cliente

---

### Estatus

- [x] Identificado como bloqueante para MVP (08 ene 2026)
- [x] Especificación técnica completada
- [x] Aprobado para desarrollo
- [x] En desarrollo
- [x] En testing (TC-CLIENT-001 a TC-CLIENT-004)
- [x] Listo para MVP

---

### FUNCIONALIDAD 2.2: BaseScreenLayout - Widget de Layout Consistente

#### Fecha de planeación: 14 Enero 2026
#### Prioridad: **Media (P1 - Mejora UX)**
#### Estatus: Por iniciar

---

#### Contexto

La app está orientada a adultos mayores que necesitan una experiencia **predecible y consistente** en todas las pantallas. Actualmente, cada pantalla tiene su propia estructura, lo que puede generar confusión sobre dónde están los botones principales.

**Problema identificado:**
- Botones principales (CTAs) en diferentes ubicaciones entre pantallas
- Contenido sin scroll cuando crece (problemas en dispositivos pequeños)
- Falta de consistencia dificulta aprendizaje para adultos mayores

**Solución:**
Crear un widget base reutilizable (`BaseScreenLayout`) que estandarice el layout con:
- ✅ Contenido scrollable (adapta a cualquier tamaño de pantalla)
- ✅ Footer sticky con botones principales (siempre en la misma posición)
- ✅ Soporte para múltiples botones en footer
- ✅ Semántica completa para TalkBack

---

#### Historia de Usuario

```
Como adulto mayor con baja visión
Quiero que todos los botones principales estén siempre en el mismo lugar en cada pantalla
Para poder predecir dónde están y usarlos sin confusión
```

---

#### Criterios de Aceptación Funcional

**Layout Estándar:**
- [ ] Todas las pantallas usan el mismo widget base
- [ ] Contenido es scrollable automáticamente si excede el tamaño de pantalla
- [ ] Footer con botones principales siempre visible (sticky)
- [ ] Footer soporta 1-3 botones (ej: secundario + principal)
- [ ] AppBar con título y botón "Atrás" opcional
- [ ] Espaciado consistente en todas las pantallas (24dp padding)

**Accesibilidad:**
- [ ] Semántica completa para TalkBack
- [ ] Botones en footer tienen mínimo 80dp altura
- [ ] Footer se anuncia como región landmark
- [ ] Navegación con TalkBack es predecible

**Aplicación Inmediata:**
- [ ] `RemoteControlHostScreen` refactorizado para usar `BaseScreenLayout`
- [ ] Botón "Terminar Sesión" siempre visible en footer
- [ ] Código de sesión + instrucciones scrollable

---

#### Criterios de Aceptación Técnico

**Archivo nuevo:**
- [ ] `lib/widgets/base_screen_layout.dart` creado

**API del Widget:**
```dart
BaseScreenLayout(
  title: 'Control Remoto',           // Título del AppBar
  showBackButton: true,               // Mostrar botón "Atrás" (opcional)
  content: [                          // Lista de widgets scrollable
    ConnectionStatusIndicator(...),
    SessionCodeDisplay(...),
    // ... más widgets
  ],
  footerActions: [                    // 1-3 botones en footer sticky
    AccessibleButton(
      label: 'Terminar Sesión',
      icon: Icons.stop,
      onPressed: () => ...,
      isDestructive: true,
    ),
  ],
)
```

**Estructura Interna:**
```dart
Scaffold(
  appBar: AppBar(
    title: Text(title),
    leading: showBackButton ? BackButton() : null,
  ),
  body: SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(24.0),
      child: Column(
        children: content,
      ),
    ),
  ),
  persistentFooterButtons: footerActions,  // Sticky footer
)
```

**Características Técnicas:**
- [ ] Usa `Scaffold` + `persistentFooterButtons` para footer sticky
- [ ] Usa `SingleChildScrollView` para contenido scrollable
- [ ] `SafeArea` automático para evitar notches/bordes
- [ ] Padding consistente: 24dp en contenido, 16dp entre elementos del footer
- [ ] Semántica con `ExcludeSemantics` en decoraciones visuales
- [ ] Footer con `Semantics(label: 'Acciones principales', container: true)`

---

#### Aplicaciones por Pantalla

| Pantalla | Footer Actions | Content | Prioridad |
|----------|----------------|---------|-----------|
| **RemoteControlHostScreen** | "Terminar Sesión" | Status + Código + Instrucciones | P0 (Inmediato) |
| **WhatsAppScreen** | "Enviar" o "Volver" | Lista de contactos o chat | P1 (Futuro) |
| **VoiceCommandScreen** | "Detener" o "Cancelar" | Comandos + Feedback | P1 (Futuro) |
| **SettingsScreen** | "Guardar Cambios" | Opciones de configuración | P1 (Futuro) |

---

#### Diseño Visual

```
┌─────────────────────────────────────┐
│  ← Título de Pantalla            ⚙ │  ← AppBar (opcional back button)
├─────────────────────────────────────┤
│                                     │
│  [Contenido Scrollable]             │  ← SingleChildScrollView
│  • ConnectionStatusIndicator        │
│  • SessionCodeDisplay               │
│  • Instrucciones                    │
│  • Tarjetas informativas            │
│  • ...                              │
│  ↕ (scroll si crece)                │
│                                     │
├─────────────────────────────────────┤
│  ┌───────────────────────────────┐ │  ← Footer Sticky
│  │  [Btn Secundario] [Btn CTA]  │ │     (persistentFooterButtons)
│  └───────────────────────────────┘ │
└─────────────────────────────────────┘
```

---

#### Edge Cases y Manejo de Errores

**¿Qué pasa si el contenido es muy corto?**
- El footer permanece en la parte inferior (no flota en el medio)
- `SingleChildScrollView` con `Column` natural mantiene el footer abajo

**¿Qué pasa si hay 3+ botones en footer?**
- Advertir en documentación: máximo 3 botones recomendado
- Si se excede, los botones se envuelven (wrap) automáticamente

**¿Qué pasa en dispositivos muy pequeños?**
- Contenido siempre scrollable (no overflow)
- Footer se mantiene visible y accesible
- Botones mantienen tamaño mínimo (no se reducen)

**¿Qué pasa si no hay footerActions?**
- Footer no se muestra (comportamiento de `persistentFooterButtons`)
- Widget funciona como `Scaffold` normal

---

#### Refactorización de RemoteControlHostScreen

**Antes:**
```dart
Scaffold(
  appBar: AppBar(...),
  body: SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.all(24.0),
      child: Column(
        children: [
          ConnectionStatusIndicator(...),
          SessionCodeDisplay(...),
          // ... más contenido
          _buildActionButtons(provider),  // Botones dentro del scroll
        ],
      ),
    ),
  ),
)
```

**Después:**
```dart
BaseScreenLayout(
  title: 'Control Remoto',
  content: [
    ConnectionStatusIndicator(status: provider.status),
    SizedBox(height: 32),
    if (provider.sessionCode != null) ...[
      SessionCodeDisplay(sessionCode: provider.sessionCode!),
      // ... más contenido
    ],
  ],
  footerActions: [
    AccessibleButton(
      label: 'Terminar Sesión',
      icon: Icons.stop,
      onPressed: () => _endSession(provider),
      isDestructive: true,
    ),
  ],
)
```

---

#### Estimación de Esfuerzo

| Tarea | Esfuerzo | Prioridad |
|-------|----------|-----------|
| Diseñar API del widget | 1 hora | P0 |
| Implementar `BaseScreenLayout` | 3-4 horas | P0 |
| Refactorizar `RemoteControlHostScreen` | 2-3 horas | P0 |
| Documentar uso en CLAUDE.md | 1 hora | P0 |
| Testing con TalkBack | 2 horas | P0 |
| **TOTAL** | **9-11 horas** | **~1-1.5 días** |

---

#### Dependencias

**Ya completado:**
- ✅ `AccessibleButton` widget existente
- ✅ `RemoteControlHostScreen` estructura actual

**Requerido:**
- [ ] Ninguna dependencia externa nueva

---

#### Testing

**Casos de prueba:**
- [ ] TC-BASE-001: Contenido largo scrollable sin overflow
- [ ] TC-BASE-002: Footer sticky visible al hacer scroll
- [ ] TC-BASE-003: Múltiples botones en footer (1, 2, 3 botones)
- [ ] TC-BASE-004: Navegación con TalkBack predecible
- [ ] TC-BASE-005: Botón "Atrás" funciona correctamente
- [ ] TC-BASE-006: Layout responsive en diferentes tamaños de pantalla

---

#### Documentación

**Agregar a CLAUDE.md:**
```markdown
### BaseScreenLayout - Widget Base para Pantallas

Widget estándar para crear pantallas consistentes en toda la app.

**Uso:**
```dart
BaseScreenLayout(
  title: 'Título de Pantalla',
  showBackButton: true,
  content: [
    // Lista de widgets scrollable
  ],
  footerActions: [
    // 1-3 botones sticky
  ],
)
```

**Características:**
- Contenido automáticamente scrollable
- Footer sticky con botones principales
- Semántica completa para TalkBack
- Espaciado consistente (24dp)
```

---

#### Impacto en el Proyecto

**Beneficios:**
- ✅ **Consistencia:** Experiencia predecible para adultos mayores
- ✅ **Accesibilidad:** Footer siempre en misma posición para TalkBack
- ✅ **Escalabilidad:** Fácil crear nuevas pantallas
- ✅ **Mantenibilidad:** Cambios de diseño en un solo lugar
- ✅ **Responsive:** Funciona en cualquier tamaño de pantalla

**Pantallas afectadas:**
- RemoteControlHostScreen (refactorización inmediata)
- Futuras pantallas: WhatsApp, Voice Commands, Settings

---

#### Estatus

- [x] Especificación completada (14 ene 2026)
- [x] Aprobado para desarrollo
- [x] En desarrollo
- [x] En testing
- [x] Listo para producción
- [x] Documentado en CLAUDE.md

---

## MEJORAS POST-MVP (Funcionalidad 2.3 - Enhancements)

### Prioridad: P1-P2 (Alta, pero no bloqueante para MVP)

---

### MEJORA 2.2.1: Botón para Repetir Código de Sesión en Altavoz

#### Historia de Usuario
```
Como adulto mayor usando la app
Quiero poder repetir el código de sesión en altavoz cuando lo necesite
Para poder compartirlo con mi familiar sin tener que leerlo visualmente en la pantalla
```

#### Contexto
Durante las pruebas del TC-HP-004, se identificó que aunque el código se anuncia automáticamente al inicio, sería útil poder repetirlo bajo demanda, especialmente en casos donde:
- El usuario no escuchó el código la primera vez
- El familiar llegó tarde y no estaba presente cuando se anunció
- El usuario necesita confirmar el código nuevamente

#### Criterios de Aceptación Funcional
- [ ] Existe un botón "Repetir código" visible en la pantalla de sesión activa
- [ ] El botón tiene un ícono de altavoz/volumen para identificación rápida
- [ ] Al presionar el botón, el TTS anuncia: "Código de sesión: X, X, X, X, X, X" (cada dígito separado)
- [ ] El botón tiene tamaño mínimo de 80dp de altura (estándar de accesibilidad)
- [ ] El botón funciona con TalkBack activado
- [ ] Semantic label: "Repetir código de sesión en altavoz, Botón, Toca dos veces para escuchar el código nuevamente"

#### Criterios de Aceptación Técnico
- [ ] Botón implementado usando `AccessibleButton` widget existente
- [ ] Usa `ElevenLabsService.speak()` para reproducir el código
- [ ] El mensaje del TTS es el mismo que el anuncio inicial (consistencia)
- [ ] El botón se deshabilita temporalmente mientras reproduce el audio (evita spam)
- [ ] Se agrega a `RemoteControlHostScreen` debajo del widget `SessionCodeDisplay`

#### UI/UX
**Ubicación:** Entre el `SessionCodeDisplay` y las instrucciones "Comparte este código..."

**Diseño:**
```
┌─────────────────────────────────────┐
│   SessionCodeDisplay (código)       │
└─────────────────────────────────────┘
           ↓
┌─────────────────────────────────────┐
│  🔊 Repetir código en altavoz       │  ← NUEVO BOTÓN
└─────────────────────────────────────┘
           ↓
┌─────────────────────────────────────┐
│   Card: "Comparte este código..."   │
└─────────────────────────────────────┘
```

#### Edge Cases y Manejo de Errores
- ¿Qué pasa si el usuario presiona el botón mientras ya está reproduciendo?
  - Botón se deshabilita visualmente y no hace nada
  - TalkBack anuncia: "Esperando que termine el audio actual"
- ¿Qué pasa si ElevenLabs falla?
  - Botón sigue funcionando, pero no reproduce audio (fallo silencioso)
  - Se loggea el error en consola
  - NO se muestra error al usuario (no es crítico)
- ¿Qué pasa si el usuario tiene el volumen multimedia en 0?
  - Se reproduce de todas formas (responsabilidad del usuario ajustar volumen)
  - Considerar agregar indicador visual de "reproduciendo..." para feedback

#### Estimación de Esfuerzo
- **Desarrollo:** 2-3 horas
- **Testing:** 1 hora (TC-ACC-006 y casos nuevos)
- **Total:** 3-4 horas

#### Dependencias
- ✅ ElevenLabsService ya implementado y funcionando
- ✅ AccessibleButton widget existente
- ✅ RemoteControlHostScreen estructura ya definida

#### Estatus
- [x] Identificado durante testing (TC-HP-004)
- [x] Diseñado (especificación completa)
- [x] En desarrollo
- [x] En pruebas
- [x] Listo para producción

---

### Otras Mejoras Planeadas para 2.1

#### MEJORA 2.1.2: Ajuste de Volumen de TTS (Prioridad: P2)
- Agregar slider de volumen específico para TTS en settings
- Permitir probar el volumen con audio de ejemplo

#### MEJORA 2.1.3: Selección de Voz (Prioridad: P2)
- Permitir elegir entre voz masculina/femenina
- Agregar opción de velocidad de habla (lenta/normal/rápida)

#### MEJORA 2.1.4: Historial de Sesiones (Prioridad: P3)
- Mostrar últimas 5 sesiones remotas con fecha/hora
- Útil para auditoría y confianza del usuario

---

## REGISTRO DE CAMBIOS

| Fecha | Versión | Cambios |
|-------|---------|---------|
| 04 feb 2026 | 2.2 | **FUNCIONALIDAD 4.6 completada:** Listado de Comandos por Categorías. Incluye: 6 nuevos CommandType para categorías (listAllCommands, listCategoryAssistance/Whatsapp/Volume/Info/Settings), 7 métodos TTS en VoiceCommandProvider, UI rediseñada con iconos por categoría, NLP parser con prioridades para categorías, 5 test cases (TC-VOICE-021 a 025). Analytics renumerado a 4.7. Matriz de prioridades actualizada con 4.2 y 4.6 como completados. |
| 25 ene 2026 | 2.1 | **FUNCIONALIDAD 4.5 completada:** Comandos de Sistema + Respuestas Sociales + System Prompt Externalizado. Incluye: getTime/getDate/getBatteryLevel (Kotlin), thankYou/goodbye, conversationRejected, contador unknown con ayuda proactiva, prompt externalizado en `/lib/prompts/`, 6 nuevos CommandType, 24 test cases. Analytics renumerado a 4.6. |
| 18 ene 2026 | 2.0 | **REORGANIZACIÓN MAYOR:** Funcionalidad 4 dividida en subfuncionalidades granulares (4.1-4.5). Nueva Funcionalidad 6 (Visual Assistant) con ML/AI agregada. Arquitectura de comandos actualizada con CommandCategory + Parser Híbrido. UX simplificada con FAB push-to-talk. Gestión de Permisos renumerada como Funcionalidad 7. |
| 18 ene 2026 | 1.3 | **FUNCIONALIDAD 4.1 completada:** Voice Command Infrastructure (Core) implementado con ElevenLabs STT + flutter_tts. Incluye: VoiceCommand model, NLPParser, VoiceCommandProvider, VoiceCommandScreen, WhatsAppService platform channel, unit tests. Estatus: En desarrollo. |
| 11 ene 2026 | 1.2 | Agregada FUNCIONALIDAD 7: Configuración de Release para Producción. Renumeradas funcionalidades post-MVP (8-11) |
| 08 ene 2026 | 1.1 | Agregada sección "Mejoras Post-MVP" con mejora 2.1.1 (Repetir código en altavoz) |
| 24 dic 2025 | 1.0 | Backlog inicial creado basado en ROADMAP v1.1 y ARQUITECTURA v2.0 |

---

**Próximos pasos:**
1. ✅ Funcionalidades P0 completadas (Setup, WebRTC, Interfaz Accesible)
2. ✅ Funcionalidades de voz 4.1-4.6 completadas
3. 🔜 **SIGUIENTE:** Funcionalidad 5 - WhatsApp Integration (deep links + chat por nombre)
4. 🔜 Funcionalidad 7 - Gestión de Permisos (tutorial de onboarding)
5. Testing con usuarios reales antes de release
