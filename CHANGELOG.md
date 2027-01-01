# Changelog

Todos los cambios notables del proyecto serán documentados en este archivo.

El formato está basado en [Keep a Changelog](https://keepachangelog.com/es-ES/1.0.0/),
y este proyecto sigue [Semantic Versioning](https://semver.org/lang/es/).

---

## [Sin publicar]

### 🔘 Asistente digital: mantener pulsado el botón de encendido abre lamb y escucha (Android)
- **Idea:** como Siri. Si el usuario (o quien lo ayuda) elige **lamb como asistente digital** del teléfono, la **pulsación larga del botón de encendido** (o el gesto de deslizar desde una esquina) abre lamb **ya escuchando**, sin buscar la app ni mantener nada pulsado
- **Cómo se activa (una vez):** Ajustes → Aplicaciones → Aplicaciones predeterminadas → **Asistente digital** → lamb. En **Samsung**, además: Ajustes → Funciones avanzadas → **Botón lateral** → Pulsación larga → **Activar el asistente digital** (en vez del menú de apagado). Desde lamb: **Estado del teléfono → "Botón de encendido para hablar" → Elegir lamb como asistente** abre esa pantalla (fila opcional: no suma al aviso de "falta algo" obligatorio)
- **Qué hace al invocarlo:** `LambVoiceInteractionService` / `Session` abren `MainActivity` con una petición de escuchar (`AssistantBridge`, que queda pendiente si la app arranca en frío); Flutter vuelve al **menú principal** (donde se ve el botón de voz), vibra y llama a `startListeningHandsFree()`
- **Escucha sin mantener pulsado:** la frase se da por terminada cuando pasan **1,6 s sin palabras nuevas** (cada palabra reinicia la espera). Si no dice nada en 10 s: *"No te he oído. Inténtalo de nuevo."* (en vez de "Tiempo agotado"). El botón de siempre (mantener pulsado) no cambia
- **Ojo:** al ser asistente, lamb **sustituye a Gemini / Asistente de Google** en ese gesto. Android exige que un asistente declare un servicio de reconocimiento de voz: `LambRecognitionService` solo contesta "no disponible" (aparecerá como "lamb (solo asistente)" en las opciones de entrada de voz; no elegirlo allí). lamb **no escucha nunca por su cuenta**: solo cuando se invoca
- También responde a `ACTION_ASSIST` / `ACTION_VOICE_COMMAND` directos. Prueba por línea de comandos: `adb shell input keyevent KEYCODE_ASSIST`
- **Sin probar en un teléfono todavía** (verificado: compila, el manifiesto y los recursos están bien empaquetados, 15 pruebas nuevas). Casos en `manual-test-cases/ASISTENTE_DIGITAL.md`


### 🎙️ Voz (2): "Jubi" por "Jubilado", chats pendientes, frases con un contacto y consumo de la IA
- **Origen:** los registros del 30-31 dic (primeros con Gemini y con la +12). El usuario guarda a varios contactos como *Jubilado Pérez, Jubilado Álvarez…* y los llama **"Jubi"**; el reconocimiento lo escribe *Jubi, Hubi, Yubi, Jovi, Jupi, Hobby…*
- **Apodo cortado + variantes del reconocimiento** (`NameMatcher`): una palabra que es el **principio** de otra suena igual (*Jubi* → *Jubilado*), con la h / y / j iniciales igualadas. *Jubi / Hubi / Yubi + apellido* abre el chat del jubilado exacto; *Jovi / Jupi / Hobby + apellido* se le parece pero no es seguro, así que pregunta *"¿Es Jubilado Álvarez?"*; solo *Jubi* deja elegir entre todos. Exige 4+ sonidos y que la otra palabra sea 2 letras más larga
- **"Léeme los chats que tengo pendientes"** (el reconocimiento lo escribía *"leme los chat que tengo pendiente"*) ahora son los chats sin leer; también *chats pendientes, chats nuevos, cuántos chats tengo*. Antes se tomaba "que tengo pendiente" por el nombre de un contacto y fallaba dos veces
- **Lo que sigue a "chat" y no es un nombre** (*que tengo…, cuántos…, sin leer, nuevos*) ya no se busca como contacto
- **Una frase que no es una orden pero nombra con claridad a un contacto** (*"A ver, me llamo de Julia Dos"*) abre su chat. Exige el nombre entero y que suene igual (un nombre de pila suelto solo vale si la frase habla de chat, mensaje o llamar)
- **Versión de la app en cada registro de voz** (`appVersion`, p. ej. `1.0.0+13`) para saber qué versión causó qué. ⚠️ **Hay que actualizar las reglas de Firestore** (ver `REGISTRO_COMANDOS_VOZ.md`): si aún no admiten el campo, la app reintenta sin él y el registro llega igual
- **Consumo de la IA en Analytics:** evento `llm_call` (uso `voice`/`vision`, modelo, tokens de entrada y salida, si salió bien y el código de error). **Sin el contenido.** Se ve en Firebase → Analytics sin entrar en AI Studio; solo si el interruptor del registro de uso está encendido
- Tests: `name_matcher_test`, `voice_command_contact_matching_test`, `nlp_parser_test`, `firestore_voice_log_uploader_test`, `usage_tracking_llm_client_test`


### 🎙️ Voz: contactos por sonido, más frases y sin internet explicado (a partir de 98 registros reales)
- **Origen:** los registros de voz de dos días de un usuario real. De 54 chats pedidos por nombre, **25 terminaron en "contacto no encontrado"** (46 %) y **12 "éxitos" solo abrieron WhatsApp sin el chat** (no se sacó el nombre). Solo ~10 abrieron de verdad el chat pedido. (Los ejemplos de abajo son nombres inventados con los mismos sonidos: los contactos reales no se guardan en el repositorio.)
- **Buscar contactos por cómo suenan** (`NameMatcher`, todo en el teléfono, nada sale de él): *Gilberd / Gilberdd* encuentran a **Gilbert** (d y t finales), *Laura Diez* a **Laura 10**, *Julia Dos* a **Julia 2**, *Aumadas / Haumadaz / Ahumadaz* son el mismo apellido que *Ahumada* (h muda, s/z final). Se igualan b/v, h muda, c/z/s, qu/k, ll/y, g/j, letras dobles, "s" final y los números (diez = 10). Funciona también sin internet y en la pantalla de buscar contactos
- **Solo si suena igual se abre el chat sin preguntar.** Si solo se parece (una letra de diferencia: *Carlos / Carla*, *Mario / María*) dice *"No encontré a X. ¿Es Y?"* y deja elegir: el chat equivocado es peor que preguntar. Lo que se abre siempre se dice por su nombre guardado (*"Abriendo chat de Gilbert"*)
- **El nombre se busca en toda la frase** cuando no se pudo sacar o no existe: *"Averéchate de Beatriz Ferrer en WhatsApp"*, *"Abril Chata Beatriz Ahumadas"*, *"Abre el chat de Beatriz Montero… ah, no, en Pilar Montero"*. Con varios que empatan (dos Alberto) deja elegir
- **Si falla el apellido, se ofrece el nombre de pila:** *"No encontré a Beatriz Ahumada. Tengo a Beatriz Ferrer. Elígelo si es esa persona."*
- **"Ubícame a María", "ubica a María", "ubícame el chat de María"** = "mándale un mensaje a María" (el usuario lo dice así). También: *ábreme a / el chat de, abre mi chat con, abre la conversación con, abre el WhatsApp de, háblale a, pon a, busca a, contacta con, llame a, mándale un WhatsApp a, quiero escribirle a…*. Las comillas del reconocimiento (*el "chat" de Gilberd*) y frases como *a través de WhatsApp* ya no rompen la extracción; *"el chat de WhatsApp"* ya no busca un contacto llamado WhatsApp
- **Un contacto llamado "Pilar" era inalcanzable:** el reconocimiento de comandos buscaba "pila" (batería) dentro de "Pilar". Ahora las palabras clave cortas (pila, hora, hola, fecha...) deben ser palabra entera, y pedir un chat por nombre tiene prioridad sobre los comandos del sistema
- **Mensajes sin leer, más formas de pedirlo:** *notificaciones pendientes (de WhatsApp)*, *mensajes pendientes*, *mensajes que no he leído*, *qué me han escrito*, *quién me escribió*, *hay algo nuevo en WhatsApp*, *mensajes nuevos*, *revisa mi WhatsApp*. Antes *"Tengo alguna notificación pendiente de WhatsApp"* solo abría WhatsApp
- **"Para compartir pantalla" ya no cancela:** el reconocimiento añade "para" delante y esa palabra cancelaba. Ahora "para" solo cancela si va casi sola, y las palabras de cancelar se buscan enteras (antes "repara" o "prepara" contenían "parar"). *"Ponme el día"* (como lo oye el reconocimiento) = *Ponme al día*
- **Sin internet, ahora se sabe por qué falla:** en 18 de 18 intentos el reconocimiento del teléfono no funcionó (`on_device_unavailable`) y el registro no decía el motivo. Ahora anota `on_device_unavailable:<error>` / `offline_no_voice:no_spanish_locale`; y si falta el español para usar sin conexión lo dice (*"Para hablarme sin internet falta el español en este teléfono. Pídele ayuda a tu familiar."*). **Pendiente:** ver el motivo real en su teléfono y, si es el paquete de idioma, descargarlo desde la app
- Tests: `name_matcher_test`, `voice_command_contact_matching_test`, `nlp_parser_test`, `device_contacts_provider_test`


### 🔒 Código de sesión: ahora de verdad aleatorio (había solo 8 posibles)
- **Fallo:** el código de 6 dígitos de Compartir pantalla salía de un generador lineal con `seed % 8`; esos bits bajos solo dependen de los **3 últimos bits de la hora**, así que **solo había 8 códigos posibles** (y de hecho salió el mismo, 238967, en sesiones distintas). Quien conociera el visor web podía probar los 8 y **ver y manejar el teléfono**
- **Arreglo:** `Random.secure()`: 8^6 = 262.144 códigos (dígitos 2-9, sin 0 ni 1). Verificado en el Samsung: tres sesiones seguidas dan 564267, 248585 y 263379. Tests en `remote_session_code_test.dart`
- Sigue sin haber límite de intentos en el visor ni caducidad corta del código; ver el BACKLOG


### 💬 Compartir pantalla: mandar el código por WhatsApp con la voz
- **Botón de voz abajo** en la pantalla de Control Remoto (antes estaba "Terminar Sesión"). **Terminar Sesión** pasa al contenido, bajo "Repetir código en altavoz", y también por voz
- **"Manda el código a Augusto"** ("mándale el código a María", "pásale el código a mi hija", "envía el código por WhatsApp a Juan", "manda a Augusto el código"): abre su chat de WhatsApp con el mensaje **ya escrito**: *"Necesito ayuda con mi teléfono. Entra en https://lamb-dev-36c91.web.app y escribe este código: 238967"*. Solo falta tocar enviar (no se envía solo). Dice *"Abriendo chat de Augusto. El código ya está escrito: solo toca enviar."* Funciona con los recientes y con toda la agenda. Si el contacto tiene varios números o hay varios con ese nombre, se abre la lista para elegir (sin mensaje)
- **"Abre el chat de Augusto"** sigue funcionando igual (sin mensaje). Sin sesión: *"Todavía no hay un código..."*. Sin nombre: *"¿A quién se lo mando?"*
- **"Repite el código"** ("dime el código", "cuál es el código", "otra vez el código"): lo dice dígito a dígito, igual que el botón "Repetir código en altavoz" (misma frase en `RemoteSupportConfig.spokenCode`). Funciona también desde los menús mientras haya sesión
- **"Termina la sesión"** ("cierra la sesión", "deja de compartir la pantalla"): la termina; sin sesión dice que no se está compartiendo
- El chat se abre con `https://wa.me/<número>?text=...` (`openChatByPhone(..., text:)`); `RemoteSupportConfig` guarda la dirección del visor


### 🖥️ Compartir pantalla: salir de la pantalla ya NO cierra la sesión
- **Cambio respecto a #28:** antes, la flecha o el gesto de atrás terminaban la sesión (había que evitar que quedara abierta sin que lo supieras). Eso impedía **usar el resto de la aplicación mientras un familiar ayuda** (ir a Configuración, probar otras funciones, completar un inicio de sesión...). Ahora **atrás solo sale de la pantalla** y la voz dice *"La sesión sigue abierta."*
- **Volver a entrar** en Compartir pantalla (por el menú, por voz o con el botón **Ver**) muestra la sesión tal cual: mismo código, mismo estado y el botón **Terminar Sesión**. No pide permisos ni genera otro código
- **Aviso en todos los menús** mientras haya sesión (`SharingBanner`): **una sola línea roja** (como el indicador de Android) que dice *"Compartiendo pantalla"*. **Sin botón aparte: todo el aviso es el botón** y al tocarlo abre la sesión. Pensado para quien ve poco: poco texto, mucho contraste
- **Se termina** con **Terminar Sesión** (pantalla de la sesión), desde el **visor web** (botón de desconectar) o cuando la app se reinicia (por ejemplo al actualizar). Se quitó la "red de seguridad" que terminaba la sesión al desaparecer la pantalla y la pregunta de confirmación al salir con el familiar conectado
- Con esto, quien ayuda puede salir de Control Remoto con el botón **Atrás** del visor y moverse por los menús: Configuración → Actualizar la app → Buscar


### 🗣️ Control remoto: quien ayuda puede decirle algo al usuario en voz alta
- **Botón "Hablar" en el visor web:** frases hechas (*"No toques la pantalla, te estoy ayudando."*, *"No atiendas la llamada ahora."*, *"Un momento, ya casi termino."*, *"Ya terminé. Puedes usar el teléfono."*) y un cuadro para escribir lo que quieras (hasta 200 caracteres). El teléfono **lo dice en voz alta** y **lo muestra en letra grande** en la pantalla de Control Remoto ("Tu familiar dice: ..."). Un mensaje nuevo sustituye al anterior; el recuadro desaparece al terminar la sesión
- **Aviso automático al conectarse**, sin hacer nada: *"Tu familiar se ha conectado y puede ver y manejar tu pantalla. No toques la pantalla hasta que te avise."* (antes: *"Conectado. Tu familiar ahora puede ver tu pantalla y ayudarte."*, que no decía que no tocara)
- Nuevo tipo de mensaje `say` en `RemoteCommand` (solo texto, 1-200 caracteres, sin guardar en registros). Necesita la app nueva en el teléfono y el web desplegado
- Si el usuario no oye, se sube el volumen con los botones del visor. Casos: `manual-test-cases/CONTROL_REMOTO_BOTONES.md` (18-21)


### 🐛 Las estadísticas de uso no llegaban a Firebase (verificado en el Samsung)
- **Causa 1: `duplicate-app`.** Android ya inicia Firebase por su cuenta (plugin *google-services*) y el `Firebase.initializeApp` de Dart fallaba con `[core/duplicate-app]`; las estadísticas se activaban después de esa llamada y nunca llegaban a activarse. Ahora `duplicate-app` se da por bueno (ya está inicializado) y las estadísticas se activan igualmente
- **Causa 2: R8 quitaba componentes de Firebase en la versión release.** El arranque decía `Could not instantiate ...CrashlyticsRegistrar` (también Installations y Messaging): el constructor vacío de cada `ComponentRegistrar` desaparecía y Crashlytics no funcionaba. Reglas `-keep` en `proguard-rules.pro`
- **Verificado con el interruptor encendido:** salen `first_open`, `session_start`, `screen_view` (pantalla por nombre de clase) y `phone_health`, y la subida a Google responde 204. Crashlytics arranca (19.4.4)
- Ver los eventos al momento: `adb shell setprop debug.firebase.analytics.app com.accessibilityapp.lamb` (consola de Firebase → Analytics → DebugView)


### 🩺 Salud: si la IA falla, se lee igualmente con el teléfono (nunca un error)
- **Antes** solo se pasaba a la lectura del teléfono si no había red; cualquier otro fallo de la IA (clave rechazada, país sin servicio, saturada, tiempo agotado, respuesta vacía) mostraba *"No pude leer la foto"* y un diálogo de error
- **Ahora, con cualquier fallo de la IA**, Salud lee el texto reconocido en el teléfono, con su aviso de poca fiabilidad, sin diálogo de error. Como **hay internet**, el aviso no dice "no tengo internet": *"Ahora no puedo usar la inteligencia artificial. Voy a leerte solo el texto que reconozco en la foto..."*, y la pantalla titula *Lectura básica*. El botón de voz no pasa a naranja (solo si de verdad no hay red) y no anuncia "Ya hay internet" al cambiar la conexión
- Sigue el botón **Leer con internet** para reintentar con la IA
- Los comandos de voz ya eran así: si la IA falla, se queda con el parser local. Las **preguntas** sobre una foto y **Leer mis fotos** no tienen equivalente sin IA: ahí sí se avisa del fallo


### 🤖 IA: Gemini como proveedor por defecto (Anthropic no da servicio en Venezuela)
- **Problema:** en el teléfono de quien usa la app (Venezuela) Salud, el lector de fotos y los comandos de voz con IA daban *LLM_API_KEY_INVALID*: Anthropic responde 403 ("Request not allowed") desde países sin servicio, aunque la clave sea válida
- **Ahora el proveedor por defecto es Gemini 3.8 Flash** (`gemini-3.8-flash`) por el endpoint compatible con OpenAI de Google (Venezuela está en su lista de regiones). Key en `Secrets.geminiApiKey` (**con facturación activada**: en el plan gratuito Google puede usar el contenido para mejorar sus productos)
- Se envía `reasoning_effort` (low por defecto) y 1.500 tokens de margen sobre `max_tokens`, porque los modelos de Gemini razonan siempre y el razonamiento cuenta dentro del límite
- Claude y OpenAI siguen disponibles: `--dart-define=VISION_PROVIDER=anthropic|openai_compatible` (y `COMMANDS_LLM_PROVIDER` para los comandos). Sin key de ejemplo (`YOUR_...`) dice "no configurada" sin llamar a la red
- Declaración de privacidad: *"servicio de IA (Google Gemini)"*. **Sin verificar contra la API real** (hace falta la key): ver `gemini_provider_test.dart` para lo que sí se comprueba

### 📊 Estadísticas de uso y cierres inesperados (Firebase Analytics + Crashlytics)
- **Para saber cómo usa la app quien la lleva a diario**, sin crear colecciones en Firestore: eventos en **Firebase Analytics** (consola de Firebase → Analytics) y cierres inesperados en **Crashlytics**
- **Qué se anota (sin contenido personal):** pantallas que se abren (`screen_view`, por nombre de clase), botones del menú pulsados (`menu_command`: comando + origen botón), resultado de cada petición de voz (`voice_result`: comando, resultado, motivo, motor, si había internet; **nunca lo que se dijo**), errores mostrados (`app_error`: categoría, código, servicio) y **estado del teléfono al abrir** (`phone_health`: accesibilidad, micrófono, contactos... 1/0, una vez por arranque). Analytics añade solo primera apertura, sesiones, tiempo de uso y versión
- **Apagado por defecto.** Lo enciende el mismo interruptor del registro de uso (**Estado del teléfono → Registro de uso → "Enviar el registro de uso para las pruebas"**; antes "Registro de comandos de voz"). Identificador: el mismo código al azar de 24 caracteres
- **Sin identificador de publicidad** (permisos `AD_ID` y `ACCESS_ADSERVICES_AD_ID` eliminados; señales de anuncios apagadas). Solo Android: iOS y web no envían nada
- **Falta (consola):** activar *Google Analytics* en Firebase (Configuración del proyecto → Integraciones) y **volver a descargar `google-services.json`** a `android/app/` (ahora no trae `analytics_service`), y activar **Crashlytics** (Calidad → Crashlytics). Hasta entonces la app funciona igual y no envía nada
- Plugin de Crashlytics para Gradle 3.0.2 (pide *google-services* 4.4.2). Tests: `usage_analytics_test.dart`

### 🎙️ Sin internet, el botón de voz escucha a la primera
- **Problema:** sin internet, la primera pulsación solo decía *"No hay internet. Aun así puedes hablarme..."* y no dejaba hablar; había que volver a pulsar
- **Ahora** escucha enseguida con el reconocimiento del teléfono (frases sencillas); el botón naranja ya indica que no hay internet. Sin voz del teléfono sigue recordando los botones. Si la conexión falla a mitad de camino (internet "dudoso"), sí se explica la alternativa


### 🍎 iOS vuelve a compilar (Swift Package Manager activado)
- **Problema:** desde que Salud usa ML Kit (reconocimiento de texto sin internet), `flutter build ios` fallaba: `google_mlkit_commons` y `google_mlkit_text_recognition` **solo** admiten Swift Package Manager y el `pubspec.yaml` lo tenía desactivado. Android no se veía afectado
- **Arreglo:** `enable-swift-package-manager: true`. Xcode añade la integración al proyecto (`project.pbxproj`, esquema `Runner`, `Package.resolved`). `flutter_tts` y `mic_stream` siguen con CocoaPods y conviven. Compila (`--release`) y **abre** en iPhone 15 Pro (iOS 27); la *debug* se cierra al abrir (Firestore, ver `DISTRIBUCION.md`); la primera compilación descarga ~1.5 GB
- Firebase **no está configurado para iOS** (`firebase_options.dart` lanza error y la app sigue sin Firebase): ahí no funcionan compartir pantalla ni el registro de uso. Distribuir en iOS: ver `DISTRIBUCION.md` § iOS

### 🟠 Icono nuevo de la app
- **Una "L" blanca gruesa con ondas de sonido sobre naranja intenso `#FF6D00`**: llamativo, de alto contraste (muy legible aunque se vea poco) y con la idea de "lamb + voz"
- **Android:** icono adaptable (fondo naranja + "L" en la zona segura, así lo recorta bien cada fabricante: círculo, cuadrado redondeado...), **icono monocromo** para los iconos temáticos de Android 13+ y el clásico de siempre para Android 7. **iOS:** todos los tamaños, sin transparencia. **Web:** iconos de la página, `maskable`, favicon (64 px) y color del tema del navegador naranja
- Los dibujos originales (SVG) y cómo regenerar los PNG están en `design/app_icon/`
- Verificado en el Samsung (adaptable, bien centrado y recortado) y en el iPhone. Sin ver: el icono temático monocromo de Android 13+ y la ficha de Firebase App Distribution

### 🖱️ Control remoto desde el navegador: botones del teléfono, deslizar y mantener pulsado
- **Barra de botones bajo el vídeo:** **Atrás**, **Inicio**, **Recientes**, **Notificaciones**, **Bajar volumen** y **Subir volumen** (volumen de medios, un escalón, con la barra de volumen de Android a la vista), como los del propio teléfono (el servicio de accesibilidad pulsa la acción global de Android). Antes quien ayudaba solo podía tocar la pantalla y no había forma de volver atrás o ir al inicio
- **Deslizar:** arrastrar sobre el vídeo (ratón o dedo) hace el mismo deslizamiento en el teléfono, con la misma velocidad; sirve para desplazar listas, cambiar de página o bajar el aviso. **La rueda del ratón** (o el trackpad) desplaza el teléfono, un cuarto de pantalla por cada giro
- **Mantener pulsado** sobre el vídeo = pulsación larga en el teléfono (menús, seleccionar texto, mover iconos)
- **Escribir texto en el teléfono:** botón **Escribir** abre un cuadro (hasta 500 caracteres) con **Insertar** (donde esté el cursor), **Reemplazar** (cambia todo el campo; vacío lo borra) e **Intro** (buscar / enviar). Antes hay que tocar el campo en la pantalla del teléfono. Usa el servicio de accesibilidad sobre el campo con el cursor; **el texto no se guarda ni se escribe en el registro**. Si no hay campo con el cursor no hace nada (antes al apoyar) para poder distinguirlo de un arrastre
- El mensaje del canal de datos pasa a `RemoteCommand` (`tap`, `long_press`, `swipe`, `button`): el teléfono **solo ejecuta** esos tipos (más `text` y `enter`), con posiciones entre 0 y 1 y los seis botones de la lista (nada de apagar, bloquear ni captura de pantalla). Lo demás se ignora
- Casos manuales en `manual-test-cases/CONTROL_REMOTO_BOTONES.md`. Sin verificar con un teléfono real todavía


### 🎙️ Abrir opciones del menú por su número, con la voz
- **"Abre la opción 4", "opción 4, 1"** y variantes: "opción cuatro uno", "la segunda opción", "abre el 4 y luego el 1", "pulsa la 2". Hasta tres niveles (categoría, opción, botón). También entiende cuando el reconocedor junta los números ("opción 41")
- **Depende de dónde estés:** en el **menú principal**, el primer número abre esa categoría y los siguientes pulsan lo de dentro; **dentro de una categoría**, el primer número es una opción de esa categoría y el segundo, un botón (en las filas de dos botones, como Bajar / Subir). Antes no existía el comando
- Con una cadena no se lee antes la lista de la categoría: va directo a la acción (dos frases seguidas se cortan). Hace exactamente lo mismo que pulsar el botón
- Si el número no existe (*"El menú solo tiene 5 opciones."*), si la fila tiene dos botones (*"Esa opción tiene 2 botones. Di "bajar volumen" o "subir volumen"."*) o si hay otra pantalla delante (*"Ahora no estás en un menú. Toca Volver..."*), lo dice
- Cada pantalla de menú se registra en un `MenuNavigator` y dice si es la visible. Está en el tutorial y en la lista de comandos

### 💬 Chats sin leer: de cualquier día, separados por día, y más formas de pedirlo (Funcionalidad 14)
- **Separa los chats por día:** *"Tienes mensajes sin leer de 4 chats. De hoy: Ana y Beto. De ayer: Carla. De días anteriores: Dani."* Los días sin chats no se nombran; nombra como mucho 5 (hoy, ayer, antes) y dice cuántos faltan. Lo que no se reconoce (otro idioma de WhatsApp) cuenta como "días anteriores", nunca como hoy ni ayer. "Ayer" se reconoce aparte (también como fecha: el 12 de diciembre si hoy es 13)
- **Nombra todos los chats sin leer, sean de hoy, de ayer o de antes.** Antes solo contaba los de hoy y, con mensajes de ayer sin leer, decía *"No tienes mensajes sin leer de hoy"* sin nombrar a nadie. Era un error: el BACKLOG ya decía *"los 5 más recientes, sin filtro por día"*. Ahora: *"Tienes mensajes sin leer de 3 chats: Ana, Beto y Carla."*
- **Más formas de pedirlo:** "revisa mis WhatsApps sin leer" no se reconocía ("WhatsApps" en plural, y "revisa"). Ahora vale "sin leer" / "no leídos" / "por leer" junto a cualquier palabra de WhatsApp (whatsapp, wasap, güasap, mensajes, chats, grupos...) en cualquier orden, y "revisa / mira / comprueba / chequea mis whatsapps, mensajes o chats"

### 🔒 WhatsApp siempre queda en el filtro "Todos" (Funcionalidad 14)
- **Auditoría** del lector: había 7 caminos (tiempo agotado, error, WhatsApp que se va de delante, lista desplazada que esconde los filtros, restauración sin comprobar, "ya estaba puesto", muerte del proceso) en los que WhatsApp podía quedar con "No leídos" puesto. Ahora **toda salida pasa por una fase de restauración** que elige "Todos" y **comprueba** que quedó (reintenta hasta 30 veces, sube la lista, vuelve a abrir WhatsApp, va a la pestaña Chats)
- **Marca persistente** `filter_dirty`: se anota antes de tocar un filtro y se borra solo al verificar "Todos"; si lamb muere a mitad, se arregla la próxima vez
- Si aun así no se puede comprobar, lamb lo dice: *"Atención: no he podido dejar WhatsApp mostrando todos los chats. Di 'abre WhatsApp todos' para arreglarlo."*
- **Nuevo comando "abre WhatsApp todos"** ("whatsapp todos los chats", "quita el filtro de whatsapp", "arregla whatsapp") y botón **3 → 4**: abre WhatsApp con todos los chats y se queda en WhatsApp. "Abrir WhatsApp" lo arregla solo si quedó un filtro marcado
- Verificado en el Samsung: uso normal, **interrumpido a mitad** (pulsar Inicio) y **peor estado a mano** (filtro puesto + otra pestaña). Sin verificar: lista desplazada y marca persistente. Casos en `manual-test-cases/FUNCIONALIDAD_14_CHATS_SIN_LEER.md` (A2)

### 💬 Chats de WhatsApp sin leer (Funcionalidad 14)
- Nueva opción **3 → 3 Chats sin leer** (al final de WhatsApp: no mueve ningún número) y por voz: "chats sin leer", "dime los mensajes sin leer", "quién me ha escrito", "tengo mensajes"
- Abre WhatsApp, pulsa el filtro **No leídos** con el servicio de accesibilidad, lee la lista, **quita el filtro**, vuelve a lamb y dice de qué chats son los mensajes sin leer, **cuántos chats y sus nombres, sin contar los mensajes de cada uno** (era demasiado largo; máximo 5 nombres): *"Ya he terminado. Hoy tienes mensajes sin leer de 3 chats: María, Grupo Familia y Pedro."*
- **Avisos de voz antes** (*"Voy a abrir WhatsApp... No toques el teléfono"*) **y después**. El de antes se espera a que acabe para que el resultado no lo corte
- **Solo toma el nombre, la hora y el número de mensajes** de cada fila: nunca el texto de los mensajes. Los nombres se dicen sin emojis. El registro de la app no guarda nombres
- ~~"De hoy"~~ **Sustituido (15 dic 2026):** se nombran todos los chats sin leer, sin filtrar por día
- Errores con mensaje propio: WhatsApp sin configurar, teléfono bloqueado, sin accesibilidad, sin WhatsApp, filtro no encontrado
- Funciona sin internet (solo lee la pantalla de WhatsApp)
- **Diagnóstico:** la estructura de la pantalla de WhatsApp se deja en `adb logcat -s WhatsAppUnread` con los textos tapados
- **Verificado con una cuenta real** (WhatsApp 2.26.48.78, español): cada chat es un `contact_row_container` con `conversations_row_contact_name`, `conversations_row_date` y `conversations_row_message_count` ("1 mensaje no leído", con un carácter invisible delante); los filtros son `RadioButton` con descripciones largas ("Filtro No leídos, 1, ..."). Al terminar elige **"Todos"** (son botones de opción: pulsar otra vez "No leídos" no lo quita). Las fechas antiguas salen como "5 de diciembre de 2026", que también se entienden. Los filtros aparecen cuando la lista ya cargó: se espera hasta ~10 s
- Pendiente de probar: varios chats, grupos con emojis, más de 5, desplazamiento y otros idiomas. Ver `manual-test-cases/FUNCIONALIDAD_14_CHATS_SIN_LEER.md`

### 🐛 Compartir pantalla: salir con "atrás" dejaba la sesión abierta
- Con el código de sesión ya generado, la flecha de volver (o el gesto de atrás) cerraba la pantalla pero **la pantalla seguía compartiéndose**: solo "Terminar Sesión" cerraba la sesión
- Ahora **atrás termina la sesión** y dice *"Has dejado de compartir tu pantalla."* Si el familiar ya está conectado, **pregunta antes** (un toque sin querer cortaría la ayuda)
- **Red de seguridad:** si la pantalla desaparece por cualquier otro camino con la sesión en marcha, la sesión se termina. Pasar a segundo plano (ir a otra app) no la cierra
- `BaseScreenLayout` admite `onBack`; `TTSFactory.setInstanceForTesting` para los tests. Casos manuales en `manual-test-cases/COMPARTIR_PANTALLA_SALIR.md`

### 🔄 Buscar e instalar actualizaciones desde lamb (Funcionalidad 17)
- Nueva opción **4 → 7 "Actualizar la app"** con dos botones, **Buscar** e **Instalar**, y por voz: "busca actualizaciones", "hay una versión nueva", "tengo la última versión", "actualiza la app", "instala la actualización"
- **Buscar** dice *"Hay una versión nueva, la 6. Tú tienes la 5."* (o *"Ya tienes la última versión"*) sin instalar nada. **Instalar** avisa de que no se toque el teléfono, descarga y la **app se actualiza sola** (~1 minuto): el servicio de accesibilidad pulsa los cuadros de Android (permiso de instalar, "¿Actualizar esta aplicación?", "Abrir"). Nunca actualiza por su cuenta
- Al abrir lamb después, dice *"La aplicación se ha actualizado. Ahora tienes la versión 6."* (o *"La actualización no se completó"*)
- Usa el **SDK oficial de Firebase App Distribution** (beta) directamente en Kotlin. El tester inicia sesión con Google **una vez** por teléfono. Hay que activar *Firebase App Testers API* en Google Cloud
- El servicio de accesibilidad se declara `isAccessibilityTool` (Android 14+ oculta a los demás las pantallas de permisos) y ve también las vistas "no importantes"
- Verificado en el Samsung (1.0.0+4 → +5, un toque): la **accesibilidad sigue activada** tras actualizar. Detalle y lo aprendido en `DISTRIBUCION.md`
- Sin verificar: el inicio de sesión de Google en navegadores que no devuelven a la app (Samsung Internet) y que se pulse "Abrir" al terminar

### 🐛 "Ponme al día" no decía la hora ni la fecha
- Solo se oía *"¿Qué quieres hacer? Mantén pulsado el botón para decírmelo."*; el saludo, la hora y la fecha solo aparecían en pantalla. Causa: eran **dos frases seguidas** y el motor de voz no espera a que acabe la primera, así que la segunda la cortaba (el mismo fallo que *"Fo-Foto hecha"* en la cámara de Salud)
- Ahora es **una sola frase**: *"Buenos días. Son las 8:30 de la mañana. Hoy es sábado 13 de diciembre. ¿Qué quieres hacer? Mantén pulsado el botón para decírmelo."*

### 💾 Salud: guardar fotos y "Mis fotos de salud" (Funcionalidad 13.3)
- Botones de la lectura: **Otra foto · [Detener / Repetir] · Guardar**, con el principal en medio como en el lector de fotos
- Botón **Guardar** en la lectura de Salud (con o sin internet): la foto va a la galería en un álbum según lo leído: **Lamb Informes**, **Lamb Recetas** o **Lamb Medicinas** (Android `Pictures/...`, sin permiso extra desde Android 10; iOS, álbum con ese nombre). No se guarda nada solo
- **La primera vez se pregunta**, con voz y diálogo, avisando de que la foto queda en la galería y, si la hay, en la copia en la nube (Google Fotos). Se recuerda la respuesta
- Nueva opción **5 → 3 Mis fotos de salud** ("mis fotos de salud", "mis medicinas", "mis recetas"): el lector de fotos solo con esos álbumes, con la regla de oro añadida a las instrucciones de la IA
- El lector de fotos admite título y mensaje de "sin fotos" propios, y la galería se puede filtrar por álbumes

### 📴 Salud sin internet y avisos de encuadre (Funcionalidad 13.5)
- **Sin internet se puede leer** (también las medicinas): la cámara funciona igual y la foto se lee con el **reconocimiento de texto del teléfono** (Google ML Kit, alfabeto latino, modelo dentro de la app)
- **Siempre, cada vez, un aviso antes de leer nada:** *"No tengo internet. Voy a leerte solo el texto que reconozco en la foto. Puede que no sea fiable y que falten o sobren palabras. Confírmalo con tu médico o farmacéutico."* Después el texto **tal cual**; las palabras dudosas se dicen como *"(dudosa: ...)"*, nunca se corrigen; "500 mg" se dice "500 miligramos". Sin preguntas
- Cuando vuelve la conexión: *"Ya hay internet. Toca Leer con internet..."* y botón **Leer con internet** (misma foto, con la IA)
- Si la IA falla por la red a mitad, pasa sola a la lectura del teléfono
- El menú y la voz ya no bloquean Salud sin internet
- **Avisos de encuadre en vivo** en la cámara guiada (Android): *"No veo letras"*, *"Se corta por la derecha..."*, *"Está muy cerca..."*, *"Las letras se ven pequeñas..."*, con el mismo reconocimiento de texto sobre la vista previa
- Nueva dependencia `google_mlkit_text_recognition` (~30 MB más en la APK universal); reglas de R8 en `android/app/proguard-rules.pro` (conservan las clases de ML Kit: sin ellas, en release el reconocimiento fallaba al arrancar y nunca reconocía nada)
- Sin texto reconocido: *"No tengo internet y no he podido leer el texto de esta foto. Cuando vuelva la conexión, toca Leer con internet y te la leo."* Ya no pide repetir la foto

### 🩺 Salud: cámara guiada y lectura de informes, recetas y medicinas (Funcionalidad 13.0 a 13.2)
- Nueva categoría **5 · Salud** en el menú principal (rosa oscuro `#AD1457`, 7:1 con blanco), al final para no mover ningún número conocido. Opciones: **5 → 1 Leer informe o receta** y **5 → 2 Leer medicina**. Por voz: "lee el informe", "lee la receta", "qué medicina es esta", "qué pastilla es", "para qué sirve esta pastilla" (este último ya no cancela por contener "para"), "comandos de salud"
- **Cámara guiada** (`GuidedCameraScreen`, módulo reutilizable: recibe qué se fotografía y devuelve la foto): explica cómo colocar el objeto y avisa por voz mientras se apunta (poca luz, demasiado brillo, mantén quieto, no se ve nítido, *"ya se ve bien"* con vibración). Análisis local de la vista previa (luz, nitidez con la varianza del laplaciano, movimiento), sin internet. Botones de 120 dp **Hacer foto** y **Linterna**; la foto pasa a la lectura sin pedir confirmación (*"Foto hecha. Leyendo, un momento."*). En la lectura, el gesto de atrás repite la foto. La foto se endereza (EXIF) y se reduce a 1568 px
- **Lectura con IA** (mismo proveedor y caché que el lector de fotos): dice si se lee con seguridad y, si no, **no lee nada** y explica por qué y cómo repetir la foto con frases fijas (borroso, reflejo, se corta por un lado, girado, no se ve el nombre, escrito a mano...). Termina siempre con *"Confírmalo con tu médico o farmacéutico."* o *"Si tienes dudas, coméntalo con tu médico."* (lo añade la app, no la IA). Aviso fijo en pantalla: *"Solo leo lo que pone. No doy consejos médicos."*
- **Preguntas por voz** sobre lo leído, que solo se responden con lo que pone la foto (las de dosis o diagnóstico se remiten al médico o farmacéutico)
- Sin internet: *"Para leer medicinas necesitas internet."* (la lectura sin conexión es la siguiente parte, 13.5)
- Botón "mantén pulsado para preguntar" extraído a `HoldToTalkButton` (lo comparten el lector de fotos y Salud) y grabación de preguntas en `SpokenQuestionRecorder`
- Nuevas dependencias: `camera` (CameraX) e `image`. La revisión de lint de release se desactiva (`checkReleaseBuilds = false`) porque se cuelga analizando el plugin de cámara con AGP 9
- Umbrales de la cámara configurables con `--dart-define` y visibles con `CAMERA_DEBUG=true` para afinarlos con papeles y cajas reales
- Documentación: `.claude/docs/FUNCIONALIDAD_13_SALUD.md` y casos de prueba en `manual-test-cases/FUNCIONALIDAD_13_SALUD.md`

### ▶️ Buscar en YouTube por voz
- Nuevo comando **"busca en YouTube recetas de arepas"** (también "pon en YouTube...", "quiero ver en YouTube...", "busca vídeos de...") y botón **Asistencia → 5 · Buscar en YouTube** (al final de Asistencia, tras "Ponme al día", compartir pantalla, tutorial y leer mis fotos). Abre la app de YouTube con los resultados; el usuario elige el vídeo
- La voz **repite lo entendido** antes de abrir (*"Buscando en YouTube: recetas de arepas"*) y se ve en pantalla. La puntuación que añade la transcripción y el "por favor" se quitan
- Desde el botón, o diciendo solo "YouTube": pregunta *"¿Qué quieres buscar en YouTube?"* y **la siguiente frase es la búsqueda** (aunque contenga palabras de otros comandos, como "para" o "hora"). Solo vale un minuto y se cancela con "cancelar", "no" o "nada"
- Lo que se busca puede contener cualquier palabra clave sin dispararse otro comando: la búsqueda se comprueba **antes** que cancelar, hora, etc.
- **Sin internet**: *"Para buscar en YouTube necesitas internet."* y no abre nada (la voz sí funciona sin conexión)
- Si no se puede abrir: *"No he podido abrir YouTube. Pide ayuda a un familiar."*
- Diseñado para **más apps**: `lib/models/search_destination.dart` (`SearchDestinations`): añadir una app es añadir una entrada (nombre hablado, host, ruta y parámetro del enlace). El parser, la IA de respaldo y los mensajes salen de ahí
- Enlace: `https://www.youtube.com/results?search_query=...` con `url_launcher` (nueva dependencia): el sistema lo entrega a YouTube y, si no, al navegador. **A verificar en el teléfono** que abre la app y no el navegador
- Queda en el registro de comandos de voz (`searchOnApp`, con motivos `asked_query`, `offline`, `not_opened`)
- Casos de prueba: `.claude/docs/manual-test-cases/FUNCIONALIDAD_15_BUSCAR_EN_YOUTUBE.md`
### ☀️ "Ponme al día" (versión 1)
- Nuevo comando **"ponme al día"** (también "buenos días", "buen día", "empezar el día", "comenzar el día", "resumen del día", "qué hay de nuevo") y botón **Asistencia → 1 · Ponme al día** (primera opción)
- La voz dice el saludo según la hora (**buenos días / buenas tardes / buenas noches**, así vale a cualquier hora), la **hora** y la **fecha**, y termina con *"¿Qué quieres hacer? Mantén pulsado el botón para decírmelo."* Lo ve también en pantalla. No escucha sola: se da otro comando como siempre
- Si no se puede leer la hora o la fecha, lo dice y sigue con el resto
- **"Buenos días" ya no se rechaza como conversación.** "Hola", "buenas tardes" y "buenas noches" siguen siendo un saludo amable, y ahora enseñan la frase: *"Si quieres que te ponga al día, di: ponme al día."*
- La rutina se comprueba antes que el comando de hora: ese comando salta con cualquier frase que contenga "hora" (también "ahora")
- La IA de respaldo también conoce el comando
- **Cambia la numeración de Asistencia:** compartir pantalla 1 → 1 pasa a 1 → 2, tutorial a 1 → 3 y leer mis fotos a 1 → 4
- Casos de prueba: `.claude/docs/manual-test-cases/FUNCIONALIDAD_16_PONME_AL_DIA.md`
- Pendiente (funcionalidad 14): añadir el paso de los chats de WhatsApp sin leer

### 📊 Registro de comandos de voz
- Cada petición de voz se anota: lo que se transcribió, **con o sin internet**, qué motor lo transcribió (ElevenLabs o la voz del teléfono), si lo interpretó el parser local o la IA de respaldo, qué comando entendió y el **resultado** (bien / no entendido / falló, con el motivo: `contact_not_found`, `stt_unavailable`, ...)
- **En el teléfono siempre** (últimos 500) y **en Firestore (`voice_logs`) solo si quien ayuda lo activa** en Estado del teléfono → "Registro de comandos de voz" (apagado por defecto; al activarlo envía también lo ya guardado). Sin internet, Firestore lo guarda y lo envía después
- La pantalla muestra cuántos hay y los últimos 5. Los botones del menú no se registran
- Registrar nunca rompe ni retrasa la voz
- Reglas de Firestore y guía de análisis: `.claude/docs/REGISTRO_COMANDOS_VOZ.md` (**hay que pegar las reglas en la consola**)
- Declaración de privacidad actualizada

### 📇 Contactos guardados con la app abierta
- Si un comando de voz no encuentra a un contacto ("abrir chat Pedro"), antes de decir que no existe la app **vuelve a leer la agenda del teléfono y busca otra vez**. Solo si sigue sin aparecer dice "No encontré a Pedro en tus contactos". Antes la agenda se leía una vez al abrir la app y había que cerrarla y abrirla para ver un contacto recién guardado
- Solo recarga cuando no hay resultados: si el contacto ya estaba, no vuelve a leer la agenda
- La pantalla **Buscar contacto** también vuelve a leer la agenda cada vez que se abre

### 📱 Reiniciar datos móviles por voz (sin internet)
- Nuevo comando **"resetea los datos móviles"** (también "reinicia los datos", "reinicia el internet", "apaga y enciende los datos"...) y botón en **Configuración → 1 · Reiniciar datos móviles** (primera opción a propósito: pasa a menudo y tiene que ser lo más accesible; el resto de opciones de Configuración bajan un número: el volumen pasa de 4 → 1 a 4 → 2). Para cuando el teléfono no recupera la señal al salir del wifi
- Lo entiende el parser local: **funciona sin internet**. La IA de respaldo también lo conoce
- La voz avisa **antes**: "Voy a reiniciar los datos móviles. No toques ni apagues el teléfono: tarda unos segundos." y **después**: "Listo. Los datos móviles se reiniciaron con éxito." Si estaban apagados solo los enciende
- Cómo: Android no deja a una app tocar los datos móviles, así que el servicio de accesibilidad abre el panel rápido y pulsa el icono "Datos móviles" (apaga, espera 3 s, enciende; comprueba el estado leyendo el ajuste del sistema). Si el icono está en otra página del panel, la desliza. Solo actúa cuando el usuario lo pide (`MobileDataResetter.kt`)
- Tras reiniciar comprueba la conexión durante unos segundos y avisa si "Ya tienes internet" o "Todavía no hay señal"
- Fallos con mensaje claro: sin accesibilidad (remite a quien ayuda), icono no encontrado, datos que quedan apagados, iPhone
- La descripción del servicio de accesibilidad en Ajustes menciona esta función
- **Verificado en un Samsung con SIM** (camino feliz): One UI no atiende `ACTION_CLICK` en el icono del panel rápido, así que se pulsa con un toque por coordenadas. Detalle y casos pendientes en `FUNCIONALIDAD_9_REINICIAR_DATOS_MOVILES.md`

### 📶 Comandos de voz sin internet
- El **botón de voz se pone naranja** (icono wifi tachado, "Sin internet. Mantén para hablar") cuando no hay conexión de verdad; `ConnectivityService` comprueba el servidor de voz cada 15 s, al volver a la app y cuando falla la conexión de voz (cubre wifi sin salida)
- **Antes** el fallo de red se tragaba en silencio: la pantalla seguía en "escuchando" y al soltar no pasaba nada. **Ahora**, la primera vez sin internet la voz explica qué hay y recuerda los botones numerados; no se repite en cada intento
- **Con internet lento**: nuevo estado "Conectando..." (gris); si tarda más de 1,5 s la voz dice "Un momento, estoy conectando."; al conectar se calla y vibra fuerte. Soltar el botón mientras conecta cancela sin errores
- La conexión con ElevenLabs tiene límite de 6 s (antes podía colgarse más de un minuto en wifi sin salida) y el cierre del servidor a mitad de frase se avisa
- **Respaldo sin internet**: reconocimiento del propio teléfono (`speech_to_text`, `onDevice`) para frases sencillas; se salta la IA de apoyo
- "Leer mis fotos": preguntar por voz sin internet avisa enseguida con el diálogo "No tienes conexión a internet" (antes grababa al vacío y fallaba en silencio); también si la conexión de voz falla al empezar
- Android: `queries` para `RecognitionService`; iOS: `NSSpeechRecognitionUsageDescription`
- Casos de prueba: `.claude/docs/manual-test-cases/FUNCIONALIDAD_8_VOZ_SIN_INTERNET.md`

#### Pendiente de verificar en dispositivo
- Reconocimiento sin conexión en el Samsung (requiere el paquete de español offline) y en iPhone; no se pudo probar (sin dispositivo conectado)

### 📦 Distribución
- `scripts/release.sh`: sube el build number, ejecuta analyze y test, compila el APK de release firmado y lo publica en Firebase App Distribution con las notas del CHANGELOG
- Firma de release configurable con `android/key.properties` (gitignored); sin ese archivo se usa la firma de debug, así que `flutter run --release` sigue funcionando

---

## [1.8.0] - 2026-12-09

### 🖥️ Compartir pantalla sin tocar el aviso del sistema

#### Agregado
- **El aviso "¿Compartir tu pantalla con lamb?" se acepta solo**: el servicio de accesibilidad elige "Compartir toda la pantalla" (por defecto Android ofrece "Compartir una aplicación") y pulsa "Compartir pantalla". Verificado en Samsung con Android 16
  - Solo durante 15 s después de que **el propio usuario** pulsa "Compartir pantalla" (se arma al iniciar el servicio de captura y se desarma al pararlo)
  - Solo si el título del aviso nombra a esta app; nunca acepta peticiones de otras apps
  - Si un elemento no aparece o no responde, no toca nada: el usuario ve el aviso normal
  - Android sin selector (14 o anterior): solo confirma
  - Si el menú de modos no es el esperado, lo cierra y se rinde; si el selector no cambió tras elegir (otro orden de opciones), no confirma
  - Identificadores de System UI: `screen_share_permission_dialog`, `screen_share_dialog_title`, `screen_share_mode_options`, `android:id/button1`

#### Cambiado
- Si el usuario pulsa **Cancelar** en el aviso del sistema, la app sale de la pantalla de control remoto **sin mostrar ni decir ningún error** (antes mostraba un error técnico en inglés)
- El servicio de accesibilidad puede leer ventanas (`canRetrieveWindowContent`) y su descripción en Ajustes lo explica
- Al iniciar la sesión, la voz avisa **antes** de dictar el código: "Ahora te diré un código: díselo a tu familiar para que se conecte. El código es: …"

#### Notas
- "Forzar detención" de la app (o un limpiador de batería que la cierre a la fuerza) **desactiva el servicio de accesibilidad**; "Estado del teléfono" lo muestra como pendiente. Actualizar la app no lo desactiva

---

## [1.7.0] - 2026-12-09

### 🔐 Funcionalidad 7: Permisos al iniciar y "Estado del teléfono"

#### Agregado
- **Permisos al abrir la app por primera vez**: micrófono, contactos, fotos y avisos, uno tras otro, con un aviso por voz antes ("En cada aviso, toca Permitir"). Se hace una sola vez; si una actualización añade permisos se vuelve a pedir (clave `permissions_startup_v1`)
- Si falta el servicio de accesibilidad, un diálogo ("Un último paso") ofrece abrir Ajustes en su pantalla (Android 14+) o, si no existe, en la lista de Accesibilidad
- **Botón de información en la cabecera** de la home (arriba a la derecha) que abre **Estado del teléfono**, con un punto rojo si falta algo
- **Pantalla Estado del teléfono** para quien ayuda: por cada permiso/ajuste, concedido / en parte / falta (icono + texto, no solo color), si es necesario o recomendado, para qué sirve y un botón para arreglarlo. Se actualiza sola al volver de Ajustes
  - Ayuda para "Ajuste restringido": las apps instaladas desde un archivo (no desde `flutter run`) tienen bloqueado el servicio de accesibilidad hasta que se permiten los "ajustes restringidos" en la información de la app
- Canal nativo `com.accessibilityapp/phone_status` (servicio de accesibilidad activo, batería sin restricciones)
- Aviso visual "Para quien ayuda" en la pantalla del código del control remoto (no se lee en voz alta)
- Permisos Android `POST_NOTIFICATIONS` (sin él no se ve el aviso del servicio de captura en Android 13+) y `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`
- Colores de estado en `AppColors` (`statusOk`, `statusMissing`, `statusPartial`) y sus pares de contraste

#### Cambiado
- La home ya no muestra el diálogo de error al denegar el micrófono: el estado se ve en "Estado del teléfono"

#### Corregido
- `test/widgets/phone_choice_sheet_test.dart` no compilaba (`spokenNumber` estaba en la clase privada); ahora es `PhoneChoiceSheet.spokenNumber`

---

## [1.6.0] - 2026-12-09

### 💬 Funcionalidad 5: Integración de WhatsApp (contactos del dispositivo y recientes)

#### Agregado
- **Contactos favoritos de WhatsApp** (hasta 8): pantalla para verlos, añadirlos, editarlos y quitarlos, guardados en el dispositivo con Hive
- **Chat directo por voz**: "chat de María", "hablar con Juan", "mensaje a Pedro" abren el chat de ese favorito (`wa.me`, con el paquete de WhatsApp indicado)
  - Si el nombre no está en favoritos, la app lo explica y dice dónde añadirlo
- Opción **3 · WhatsApp → 2 · Mis contactos** en el menú numerado, y comando de voz "mis contactos"
- `CommandType.openWhatsAppContacts` y `runCommand(..., parameters:)` para ejecutar desde un botón lo mismo que el parser de voz

#### Cambiado (contactos del dispositivo)
- **Los contactos se leen de la agenda del teléfono**: ya no se teclea ningún número. Se elimina el formulario manual (`contact_configuration_screen`)
- Permiso de contactos (`READ_CONTACTS` / `NSContactsUsageDescription`) pedido **una sola vez**, con explicación previa, al entrar en "Mis contactos"
- "Chat de María" busca primero en favoritos y luego en **toda** la agenda: un contacto con un único móvil se abre directamente; varios resultados o varios números sin móvil abren la búsqueda para elegir
- Los números se normalizan a formato internacional con `phone_numbers_parser`. País por defecto: **Venezuela (+58)**, fijo y no dependiente del idioma del teléfono; se quita el 0 nacional (`0414 123 4567` → `+584141234567`). Antes, `ContactsProvider` suponía **México (+52)** para cualquier número sin prefijo
- **Recientes automáticos** en lugar de favoritos manuales: cada chat abierto con éxito desde la app (por botones o por voz) queda anotado solo, y "Mis contactos" muestra los 8 últimos. El usuario no tiene que teclear ni guardar nada. Abrir de nuevo un contacto lo sube al principio sin duplicarlo; el 9º expulsa al más antiguo; un chat que falla no se anota
- Tocar un contacto en la búsqueda abre su chat directamente (se elimina la hoja de acciones)
- **Contactos con alto contraste**: los recientes y los resultados de la búsqueda son botones numerados (1 = el más reciente) con un color distinto por posición (`AppColors.contactColors`, 8 colores, contraste ≥ 4,5:1), el mismo estilo del menú principal. Se elimina `ContactCard`
- `Contact` gana el campo opcional `lastOpenedAt` (Hive campo 5; compatible con lo ya guardado)
- Se elimina la dependencia `uuid`; se añaden `flutter_contacts` y `phone_numbers_parser`

#### Cambiado
- Rama actualizada con `main` tras el menú numerado: se elimina `voice_command_screen.dart`, y el tutorial y los listados "comandos de WhatsApp" salen de `HomeMenu`
- Los errores de WhatsApp se muestran desde la pantalla visible (`MenuScaffold`), ya no con `setErrorContext`

#### Corregido
- **Al leer un submenú, los números se oían "al revés"** ("abrir WhatsApp, 1; mis contactos, 2"): el texto era "1, abrir WhatsApp. 2, mis contactos." y, dicho en voz alta, el número se oye pegado al final de la frase anterior. Ahora: "WhatsApp. Hay 2 opciones. Opción 1, abrir WhatsApp. Opción 2, mis contactos."
- **La voz iba al doble de velocidad**: `TTSConfig.speed = 1.0`, pero `flutter_tts` multiplica por 2 en Android y en iOS 1.0 es el máximo; en ambas plataformas la velocidad normal es **0.5**. Ahora el valor por defecto es 0.4 (algo más lenta que la normal, para personas mayores)
- **Velocidad de la voz ajustable**: Configuración → opción 5 (*Más lenta* / *Más rápida*) o por voz (*"habla más despacio"*, *"habla más rápido"*). 11 niveles, con tope en los extremos; lo dice ya con la nueva velocidad y se **recuerda** entre sesiones (Hive, caja `settings`)
- **Botones con texto de dos líneas se cortaban** (la segunda línea quedaba a medias): `AccessibleButton` tenía altura fija de 80 dp; ahora es un mínimo. Lo mismo en el botón de voz fijo y en "Volver". Afecta a todas las pantallas que usan `AccessibleButton`
- **El botón *Escuchar opciones* del modal queda fijo abajo**; solo se desplazan el título y los números
- **El modal de elegir número se cierra con el botón Atrás / gesto de volver de Android y con el gesto de volver de iOS** (deslizar desde el borde izquierdo). Es una ruta propia (`showGeneralDialog`), porque iOS no da ese gesto a los `showModalBottomSheet`. Al abrirlo, el buscador pierde el foco (se oculta el teclado)
- **Modal de elegir número** rehecho para baja visión: opciones numeradas y de colores distintos, sin botón "Cancelar" (se cierra tocando fuera) y un botón gris *Escuchar opciones* que las lee en voz alta (también al abrir, salvo con TalkBack)
- El intent del chat no indicaba el paquete de WhatsApp: en Android 11+ `resolveActivity` no lo veía y siempre caía al plan B (abrir WhatsApp sin el chat)
- Eliminados los `debugPrint` con emojis del extractor de contactos

---

## [1.5.0] - 2026-12-09

### 🔢 Funcionalidad 3.1: Menú principal numerado

#### Agregado
- **Pantalla principal tipo centralita**: 1 Asistencia, 2 Información, 3 WhatsApp, 4 Configuración
  - Botones de ancho completo (≥ 100 dp) con número grande, icono y texto de 28 sp
  - Un color por categoría con contraste ≥ 4.5:1 comprobado por test; alto contraste en negro/amarillo
  - Botón de voz "Mantén presionado para hablar" fijo en la home y en todos los submenús
- **Submenús numerados** con botón "Volver" grande y título con el número de la opción
  - Al entrar, la app lee el contenido (solo si TalkBack no está activo)
  - Hora, fecha, batería, volumen y contraste se muestran en grande además de decirse
- **Menú como fuente única** (`lib/models/home_menu.dart`): tutorial y "comandos de…" se generan desde él

#### Cambiado
- **Colores en un solo archivo** (`lib/config/app_colors.dart`) y **espaciados en otro** (`lib/config/menu_layout.dart`): menú, botón de voz y los dos temas leen de ahí. El test de contraste comprueba todas las parejas texto/fondo de la paleta y dice cuál falla
- Separación entre opciones del menú: 16 → 28 dp
- La barra superior del tema estándar es azul oscuro con texto blanco (antes: blanco sobre blanco)
- El tutorial explica el menú con números ("para leer tus fotos, toca 1 y luego 3")
- "Silencio" y "Bajar volumen" no bajan la voz de la app del 10 %
- El botón de voz corta la lectura en curso en lugar de ignorar el toque
- `voice_command_screen.dart` sustituido por `home_screen.dart` + `menu_category_screen.dart`

#### Corregido
- **"Abrir WhatsApp" no abría WhatsApp** (solo lo decía). Ahora llama al canal nativo y declara `com.whatsapp` en `<queries>` (Android 11+)
- La home mostraba un botón "Volver" sin destino
- `BaseScreenLayout`: ancho negativo del footer durante el arranque (`BoxConstraints has a negative minimum width`)
- Eliminados los `debugPrint` temporales con emojis de `VoiceCommandProvider`

---

## [1.4.0] - 2026-12-08

### 📷 Funcionalidad 6.4: Lector de Fotos (Fase 2) 🧪

#### Agregado
- **Preguntar sobre la foto** - Preguntas por voz sobre la foto ya leída
  - Botón de 88dp: mantener pulsado mientras se habla, o tocar para empezar y tocar para enviar
  - Compatible con TalkBack (doble toque para empezar y para enviar)
  - Transcripción con ElevenLabs y respuesta en voz alta sobre la misma foto
  - Preguntas y respuestas en el panel; historial por foto, solo en memoria
  - Sin reintentos automáticos; *Reintentar* reenvía la última pregunta
- **Ampliar foto** - Modo zoom con pellizco y desplazamiento (desactiva el deslizamiento mientras está activo)
- Error accesible `MIC_PERMISSION_DENIED`

### 🧠 Capa de IA unificada (ADR-001)

#### Cambiado
- Nueva capa `lib/services/llm/` (`LLMClient`, `LLMConfig` por uso, factory, errores) compartida por el parser de comandos de voz y el lector de fotos
- `VisionService` → `ImageReaderService` (solo prompt y parseo)
- `LLMParserService` migrado a `LLMClient`, mismo contrato (`null` ante errores)
- Prompt caching de Anthropic: system + imagen en el lector, prompt de sistema en el parser
- Variables `COMMANDS_LLM_*` para cambiar el proveedor del parser de voz; `VISION_*` sin cambios

#### Corregido
- **El fallback con IA del parser de voz no funcionaba**: usaba `claude-3-haiku-20240307`, retirado el 20 de abril de 2026. Ahora usa `claude-haiku-5-5` con `effort: low`
- Eliminados los `debugPrint` temporales con emojis de `LLMParserService`

#### Documentación
- Declaración de privacidad para Google Play actualizada (fotos y voz enviadas a servicios externos)
- ADR-001 marcado como implementado; casos de prueba manuales de la Fase 2

---

## [1.3.0] - 2026-10-25

### 📷 Funcionalidad 6.4: Lector de Fotos de la Galería (Fase 1) 🧪

#### Agregado
- **ImageReaderScreen** - Fotos de la galería a pantalla completa
  - Navegación deslizando o con botones grandes Anterior / Siguiente (88dp, 24sp)
  - Panel de descripción con tipo de imagen (chat, foto, resultados médicos, documento)
  - Botón central contextual: Leer foto / Leyendo / Detener / Repetir / Reintentar
  - Ocultar texto para ver la foto completa
- **ImageReaderProvider** - Lectura automática tras 2 s en una foto (`IMAGE_READER_DWELL_MS`)
  - Caché de descripciones en memoria (volver a una foto no tiene coste)
  - Cancela la lectura al cambiar de foto; ignora respuestas tardías
  - Sin reintentos automáticos; pausa la lectura tras un error de configuración
  - Paginación de la galería (50 fotos por página)
- **VisionService** - Abstracción de IA de visión (patrón factory, igual que TTS)
  - `AnthropicVisionService` (default, Claude Haiku 5.5, reutiliza `claudeApiKey`)
  - `OpenAICompatibleVisionService` (OpenAI, DeepSeek, Gemini, Ollama) vía `--dart-define`
- **GalleryService** - Permisos y carga de fotos con `photo_manager`
- **Comando de voz** `openImageReader`: "leer mis fotos", "ver fotos", "abre la galería"...
- Botón **"Leer mis fotos"** en la pantalla principal
- Permisos Android `READ_MEDIA_IMAGES`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` (≤32)
- Códigos de error `VISION_*` y `GALLERY_*` con mensajes accesibles
- `vision.env.example.json` para configurar proveedores alternativos

#### Dependencias
- `photo_manager: ^3.12.0`
- `fake_async: ^1.3.1` (dev)

#### Documentación
- `.claude/docs/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md` (setup, proveedores, costes, privacidad, fase 2)
- `.claude/docs/manual-test-cases/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md` (22 casos)

---

## [1.2.0] - 2026-01-24

### 🤖 Feature 4.4: LLM Remote Enhancement ✅

#### Agregado
- **LLMParserService** - Parser híbrido con Claude API fallback
  - Usa Claude 3 Haiku para parsing de lenguaje natural
  - Timeout de 3 segundos máximo
  - Extrae comandos estructurados de frases naturales
  - Soporta extracción de parámetros (ej: nombres de contactos)
  - Retorna `null` gracefully en errores (no lanza excepciones)

- **LLMCommandCache** - Cache en memoria para optimización
  - TTL de 5 minutos por defecto
  - Máximo 100 entradas (evita memory leaks)
  - Normalización de keys (lowercase, espacios colapsados)
  - Evicción FIFO cuando está lleno
  - Reduce latencia de comandos repetidos a <50ms

- **Flujo híbrido de parsing:**
  1. Parser local de keywords (NLPParser) - <50ms, sin costo
  2. Si `unknown` → LLM fallback - 300-3000ms, $0.0001 por comando
  3. Cache para comandos exitosos

- **Integración en VoiceCommandProvider:**
  - Inyección opcional de `LLMParserService`
  - Fallback solo cuando parser local retorna `unknown`
  - Extracción de contactos para comando `openWhatsApp`
  - Logging detallado del flujo híbrido

- **Configuración:**
  - `claudeApiKey` agregado a `secrets.example.dart`
  - Error codes específicos para LLM (rate limit, timeout, parse error)
  - Categoría de error `ErrorCategory.llm`
  - Mensajes de error accesibles en español

- **Documentación:**
  - Manual test cases completo (18 test cases: 12 P0, 6 P1)
  - Ejemplos de frases naturales reconocidas
  - Estimación de costos de API ($6/mes para 1000 usuarios)
  - Guía de privacidad y seguridad

#### Características Clave
✅ **Lenguaje natural:** Reconoce frases como "necesito que alguien me ayude"
✅ **Extracción de contactos:** "quiero hablar con mi hija María" → extrae "maría"
✅ **Cache inteligente:** Reduce latencia y costos en comandos repetidos
✅ **Degradación graceful:** Si LLM falla, cae a "No entendí el comando"
✅ **Opcional:** App funciona sin Claude API key (solo parser local)
✅ **Económico:** ~$0.0001 por comando LLM (~$6/mes para 1000 usuarios)

#### Variaciones de Comandos Reconocidas
- **Request Help:** "necesito ayuda", "ayúdenme", "requiero asistencia"
- **Toggle Contrast:** "ponme los colores más fuertes", "aumenta el contraste"
- **Volume:** "sube el sonido", "baja un poco", "ponlo al máximo", "silencia"
- **Open WhatsApp:** "hablar con María", "llama a Juan", "escríbele a Pedro"

#### Archivos Agregados
- `lib/services/llm_parser_service.dart` (~180 líneas)
- `lib/services/llm_command_cache.dart` (~85 líneas)
- `.claude/docs/manual-test-cases/FUNCIONALIDAD_4.4_LLM_PARSER.md` (documentación completa)

#### Archivos Modificados
- `lib/providers/voice_command_provider.dart` - Integración flujo híbrido
- `lib/config/secrets.example.dart` - Claude API key
- `lib/main.dart` - Provider injection
- `lib/errors/error_codes.dart` - Códigos LLM
- `lib/errors/error_category.dart` - Categoría LLM
- `lib/utils/error_messages.dart` - Mensajes LLM

#### Performance
- Latencia promedio LLM: 300-1500ms (depende de internet)
- Latencia cache hit: <50ms (10-30x más rápido)
- Timeout máximo: 3s (UX aceptable para adultos mayores)

#### Costos Estimados
- Por comando LLM: ~$0.0001 USD
- Mensual (1000 usuarios, 10 comandos/día, 20% LLM): ~$6 USD
- Cache reduce costos 50-70%

---

## [1.1.0] - 2026-01-10

### 🚨 Gestión Centralizada de Errores ✅

#### Agregado
- **ErrorHandlerService** - Servicio central único para manejo de errores
  - Normaliza ANY tipo de error (AppError, PlatformException, FirebaseException, SocketException, etc)
  - Genera mensajes accesibles automáticamente en español
  - Reproduce errores con TTS (ElevenLabsService)
  - Muestra diálogos modales (80dp botones, 24sp texto, Semantics)
  - Botón "Cerrar" + "Reintentar" (condicional)
  - Logging centralizado en memoria (máx 100 logs)

- **LoggerService** - Logging en memoria (singleton)
  - Soporta levels: DEBUG, INFO, ERROR
  - Buffer en memoria (FIFO, máx 100 entries)
  - Integración con dart:developer

- **Estructura de errores:**
  - `AppError` - Modelo base unificado
  - `ErrorCategory` - Enums: PlatformChannel, Firebase, ElevenLabs, WebRTC, Network, Unknown
  - `ErrorCodes` - Códigos normalizados por categoría (40+ códigos)
  - `ErrorMessages` - Mensajes accesibles para usuario (español, TTS-ready)

- **Guía de uso:**
  - `ERROR_HANDLER_GUIDE.dart` - 4 casos de uso reales con ejemplos
  - Documentación completa en CLAUDE.md

- **Actualización de Providers:**
  - `ErrorHandlerService` registrado como Provider
  - `LoggerService` registrado como Singleton

#### Características Clave
✅ **Centralizado:** Un único punto de entrada para TODOS los errores
✅ **Accesible:** Diálogos modales + TTS obligatorio para adultos mayores
✅ **Consistente:** Misma experiencia de error en toda la app
✅ **Sin reintentos automáticos:** Usuario controla reintentos
✅ **Debuggable:** Códigos normalizados + logging centralizado
✅ **Flexible:** Soporta 5 categorías + custom AppError

#### Requisitos Cumplidos
- ✅ Diálogos modales (más visibles para baja visión)
- ✅ Botones grandes (80dp) + texto grande (24sp)
- ✅ TTS integrado
- ✅ Botón "Cerrar" + "Reintentar" (condicional)
- ✅ Mensajes básicos (sin jerga técnica)
- ✅ Logging en memoria (no en disco)
- ✅ Sin WhatsAppService (feature futuro)

---

## [1.0.0] - 2025-12-27

### Setup Inicial ✅

#### Agregado
- Proyecto Flutter configurado con estructura base
- Tema accesible implementado (WCAG 2.1 AA)
  - Texto mínimo: 24sp
  - Botones mínimo: 80dp altura
  - Alto contraste de colores
  - Semantics completos en todos los widgets
- Pantalla Home con navegación básica
- Inicialización de Firebase (Firestore + FCM)
- Inicialización de Hive (base de datos local)
- 13 dependencias principales instaladas:
  - State management: `provider`
  - Firebase: `firebase_core`, `cloud_firestore`, `firebase_messaging`
  - Networking: `http`, `dio`, `web_socket_channel`
  - Storage: `hive`, `hive_flutter`
  - Features: `flutter_webrtc`, `flutter_accessibility_service`, `permission_handler`

#### Configurado
- Android minSdkVersion: 24 (Android 7.0)
- Android targetSdkVersion: 34 (Android 14)
- Package name: `com.accessibilityapp.lamb`
- Firebase integrado con `google-services.json`
- Sistema de secrets gitignored (`lib/config/secrets.dart`)
- README.md con guías completas de desarrollo

#### Documentación
- README.md actualizado con:
  - Guía de ejecución en emulador Android
  - Gestión de procesos de Flutter
  - Comandos útiles para desarrollo
- CLAUDE.md - Guía de referencia del proyecto
- ARQUITECTURA_APP_ACCESIBILIDAD.md - Análisis técnico
- Reglas de desarrollo en `.claude/rules/`

---

## [Unreleased]

### Próximas Funcionalidades

#### FUNCIONALIDAD 2: Comandos de Voz
- [ ] Integración ElevenLabs STT (WebSocket)
- [ ] Provider para estado de comandos
- [ ] UI de reconocimiento de voz
- [ ] Parser de comandos en lenguaje natural

#### FUNCIONALIDAD 3: Automatización WhatsApp
- [ ] Platform Channels (Dart ↔ Kotlin)
- [ ] AssistantAccessibilityService (Kotlin)
- [ ] WhatsAppAutomation (Kotlin)
- [ ] Lógica de automatización de chats

#### FUNCIONALIDAD 4: Control Remoto
- [ ] WebRTC setup
- [ ] Firebase Firestore signaling
- [ ] Pantalla de control remoto
- [ ] Gestión de permisos (CAPTURE, FOREGROUND_SERVICE)

---

## Tipos de Cambios

- **Agregado** - Para funcionalidades nuevas
- **Cambiado** - Para cambios en funcionalidades existentes
- **Obsoleto** - Para funcionalidades que serán removidas
- **Removido** - Para funcionalidades removidas
- **Corregido** - Para corrección de bugs
- **Seguridad** - Para vulnerabilidades de seguridad

---

**Stack**: Flutter + Firebase + WebRTC + ElevenLabs
**Target**: Adultos mayores (60+) con baja visión
**Plataforma**: Android (iOS v2.0 planeado)
