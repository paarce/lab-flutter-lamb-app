# Distribución de la app (Firebase App Distribution)

Registro de cómo se publica una versión y de cómo la vive quien la instala. Escrito tras la
primera prueba real de instalación (10 dic 2026, Samsung con Android 16).

## Publicar una versión (desarrollador)

```bash
scripts/release.sh --skip-tests --group family --notes "Frase corta para el usuario"
```

- `--skip-tests` mientras sigan los 2 tests que ya fallaban (`widget_test.dart`, `requestHelp`).
- `--group` es el **alias** del grupo (no el nombre visible). Si Firebase responde 404 al
  repartir, el grupo no existe en ese proyecto: `firebase appdistribution:group:list --project lamb-dev-36c91`.
- `--no-bump` reintenta el reparto sin subir el build number (Firebase reconoce el mismo binario).
- El script cambia `pubspec.yaml` (build number): **hay que commitearlo**.
- Las notas se convierten a texto plano (App Distribution no interpreta Markdown). Por defecto
  salen del CHANGELOG, que es técnico: para usuarios reales, usar `--notes`.

### Configuración inicial (una vez)
Keystore fuera del repo (`~/.lamb-signing/lamb-release.jks`, **con copia de seguridad**) +
`android/key.properties` + App Distribution activado + grupo con testers + `firebase login`.
Detalle en README, sección "Distribución".

### Errores que ya nos pasaron
- **Grupo creado en otra cuenta/proyecto de Firebase** → 404 "Requested entity was not found".
  Comprobar que la CLI y la consola apuntan al mismo proyecto (`lamb-dev-36c91`).
- Un grupo sin testers no se conserva: añadir al menos un correo.

## Instalar la app (lo que vive el usuario)

Flujo real, con sus fricciones:

1. Llega un **correo de invitación** como tester.
2. Se abre una página: inicia sesión con su cuenta Google y acepta ser tester.
3. La página ofrece descargar el APK directamente y, además, pide **permiso de notificaciones
   del navegador**. No hace falta: se puede denegar.
4. La página sugiere instalar la app **App Tester** (el cliente de Firebase que lista las apps
   a probar y avisa de versiones nuevas). Se instala desde ahí.
5. Dentro de App Tester se toca descargar lamb. Android pide **permitir a App Tester instalar
   apps** (orígenes desconocidos para esa app). Se concede y se instala lamb.
6. Al abrir lamb, pide los permisos (micrófono, contactos, fotos, notificaciones) sin problema.
7. **Accesibilidad**: Ajustes no deja activarla ("ajuste restringido", Android 13+, porque la app
   no viene de una tienda). Aparece un aviso con dos opciones: cerrar, o ir a una página que
   explica el riesgo y cómo habilitarlo.
8. Camino que hay que seguir: **Ajustes → Aplicaciones → lamb → ⋮ (arriba a la derecha) →
   "Permitir ajustes restringidos"**; después **Ajustes → Accesibilidad → Aplicaciones
   instaladas → lamb → Activar**.

Son ~8 pasos con dos pantallas del sistema que asustan. Solo se hacen una vez por teléfono,
y la instalación la hará quien ayuda (familiar), no el usuario mayor.

### Ideas anotadas
- **No meter un tutorial dentro de la app**: cuando se llega a esos pasos ya se está dentro, y es
  una sola vez. Más útil una **guía de instalación de una página para el familiar** (con
  capturas), fuera de la app, para enviarla junto a la invitación.
- La pantalla "Estado del teléfono" ya explica el paso 8 de accesibilidad y el de ajustes
  restringidos; si en la prueba real faltó algo, ajustarla ahí.
- **Google Play (prueba interna)** eliminaría los pasos 4, 5 y 8 (App Tester, orígenes
  desconocidos y ajustes restringidos) y actualizaría solo. Requiere subir `targetSdk` (hoy 33).
  Es el siguiente salto si la instalación asusta a los testers.

## Versiones publicadas

| Versión | Fecha | Contenido |
|---|---|---|
| 1.0.0+4 | 10 dic 2026 | Primera versión: menú numerado, WhatsApp, lector de fotos |
| 1.0.0+5 | 14 dic 2026 | Salud (cámara guiada, informes, recetas y medicinas, con y sin internet), buscar en YouTube, "Ponme al día", reiniciar datos móviles, voz sin internet. **Cambian números del menú** (Asistencia y Configuración). APK de 128 MB (+30 MB por el reconocimiento de texto). Primera prueba real de **actualización** |
| 1.0.0+6 | 14 dic 2026 | **Actualizar desde lamb** (menú 4 → 7, "busca actualizaciones" / "actualiza la app"). Primera versión con la función: la +5 → +6 hay que hacerla con App Tester; desde la +6 ya puede hacerse desde lamb. Sin "Chats sin leer" (#23) |
| 1.0.0+7 | 24 dic 2026 | Todo `main`: **chats de WhatsApp sin leer** (3 → 3, siempre deja el filtro "Todos"; 3 → 4 "WhatsApp con todos los chats"), **abrir opciones del menú por número con la voz**, compartir pantalla cierra la sesión al salir con atrás. Primera versión que se puede instalar **desde lamb** (4 → 7) desde la +6 |
| 1.0.0+8 | 26 dic 2026 | **Icono nuevo** (L blanca con ondas sobre naranja), **control remoto desde el navegador** (botones Atrás/Inicio/Recientes/Notificaciones/volumen, deslizar, mantener pulsado, rueda del ratón, escribir texto) e iOS vuelve a compilar. Los botones necesitan el web desplegado (https://lamb-dev-36c91.web.app). En Venezuela la IA daba `LLM_API_KEY_INVALID` (Anthropic bloqueado) |
| 1.0.0+9 | 29 dic 2026 | **Gemini** como IA (Anthropic no da servicio en Venezuela), **Salud lee con el teléfono si la IA falla** (sin error), **voz sin internet escucha a la primera**, estadísticas de uso opcionales (Analytics + Crashlytics, apagadas; `google-services.json` aún sin Analytics) |
| 1.0.0+10 | 30 dic 2026 | **Estadísticas de uso y Crashlytics funcionando** (arreglo de `duplicate-app` y reglas R8 de Firebase); apagadas por defecto: se encienden en Estado del teléfono → Registro de uso. `google-services.json` con Analytics. Probado en el Samsung (eventos subidos con código 204 y cierres de app enviados) |
| 1.0.0+11 | 30 dic 2026 | **Compartir pantalla:** atrás ya no cierra la sesión (aviso rojo "Compartiendo pantalla" en los menús, tocarlo vuelve a la sesión), botón de voz abajo ("manda el código a X", "repite el código", "termina la sesión"), mensajes de voz de quien ayuda y aviso "no toques la pantalla" al conectarse, botones del visor (atrás, inicio, volumen, escribir, deslizar). **Código de sesión de verdad aleatorio** (antes solo 8 posibles). Visor web publicado a la vez (https://lamb-dev-36c91.web.app) |
| 1.0.0+12 | 30 dic 2026 | **Voz:** contactos por sonido (Carlet → Carled, Ángela Diez → Ángela 10), el nombre se busca en toda la frase, "ubícame a / ábreme a / háblale a…", más formas de pedir los mensajes sin leer, "para compartir pantalla" ya no cancela, y sin internet el registro anota por qué falla el reconocimiento del teléfono. Si solo se parece el nombre, pregunta antes de abrir |

Se publicó desde `main` con `scripts/release.sh --group family --notes "..."` (con los tests; ya no hace
falta `--skip-tests`). No incluye "Chats sin leer" (PR #23: la lectura de WhatsApp no está verificada).

## Actualizar: prueba con 1.0.0+5 (resultados con App Tester)

Qué mirar y apuntar aquí, en el Samsung de pruebas y en el teléfono del usuario real:

| Pregunta | Resultado |
|---|---|
| ¿Llega el correo de la versión nueva? ¿Cuánto tarda? | **Sí** llegó (14 dic) |
| ¿App Tester avisa con una notificación? | **No**, aunque el permiso de notificaciones estaba concedido. Sí lista la versión al abrir la app a mano |
| ¿Cuántos toques desde que llega el aviso hasta tener la versión nueva instalada? | |
| ¿Pide otra vez "permitir instalar apps" a App Tester? | |
| ¿Se instala encima sin desinstalar (misma firma)? | **Sí** (probado con la actualización desde lamb) |
| ¿La **accesibilidad sigue activada** (no pide "ajustes restringidos" de nuevo)? | **Sí** (Samsung, 14 dic, actualizando desde lamb) |
| ¿Se conservan los datos (contactos recientes, ajustes, registro de voz)? | |
| ¿Los permisos (micrófono, cámara, fotos, contactos) siguen concedidos? Nota: **cámara** es un permiso nuevo en esta versión | |
| ¿Cuánto tarda la descarga de 128 MB en el teléfono del usuario? | |
| ¿La app abre bien tras actualizar, sin pantalla de bienvenida de nuevo? | |


## Actualizar desde la propia app (lamb)

**Por qué:** en la prueba con 1.0.0+5, el correo llegó pero **App Tester no avisó** (aunque sí listaba la versión al abrirla).
Se añadió a lamb el comando **"busca actualizaciones" / "actualiza la app"** (menú 4 → 7). Casos:
[FUNCIONALIDAD_17](./manual-test-cases/FUNCIONALIDAD_17_ACTUALIZAR_LA_APP.md).

### Resultado verificado (Samsung, Android 16, 14 dic 2026: 1.0.0+4 → 1.0.0+5, todo desde lamb)

| Pregunta | Resultado |
|---|---|
| ¿Se puede saber desde la app si hay versión nueva? | **Sí**, con el SDK de Firebase (`checkForNewRelease`): devuelve número, nombre y notas |
| ¿Se instala encima sin desinstalar? | **Sí** (misma firma) |
| ¿La **accesibilidad sigue activada** tras actualizar? | **Sí**, sin volver a pedir "ajustes restringidos" |
| ¿Cuánto tarda? | ~45 s de descarga (128 MB, wifi) + ~15 s de cuadros: ~1 minuto, sin tocar nada |
| ¿Cuántos toques? | **1** (el botón Instalar). Antes: correo → página → App Tester → descargar → instalar |
| ¿Cuadros del sistema que hay que pulsar? | 4: (1) cuadro del SDK "Instalación desde fuentes desconocidas" → AJUSTES; (2) Ajustes → "Conceder permiso" → atrás; (3) "¿Actualizar esta aplicación?" → Actualizar; (4) al terminar "Aplicación actualizada" → Abrir. **Accesibilidad los pulsa** (el 4.º se retoma tras el reinicio de la app: añadido, sin verificar) |
| ¿Se conservan los datos? | Pendiente de comprobar (caso B4) |

### Lo que costó descubrir (para no repetirlo)

1. **Hay que activar "Firebase App Testers API" en Google Cloud.** Sin ella: `403 PERMISSION_DENIED` en
   `firebaseapptesters.googleapis.com`. Un proyecto de Firebase **es** un proyecto de Google Cloud (mismo ID); esta API se
   activa desde la consola de Google Cloud: `https://console.cloud.google.com/apis/library/firebaseapptesters.googleapis.com?project=lamb-dev-36c91`.
2. **La pantalla de instalación del SDK cerraba la app** (`You need to use a Theme.AppCompat theme`). Arreglo: estilo
   `FirebaseAppDistributionTheme` (AppCompat) y `android:theme` en `InstallActivity` en el manifiesto.
3. **Android 14+ oculta a los servicios de accesibilidad las pantallas que conceden permisos** (como el interruptor de
   "Instalar apps desconocidas"). Para verlas el servicio debe declarar `android:isAccessibilityTool="true"` (lamb lo es: ayuda
   a personas con baja visión). Sin eso, accesibilidad no veía ni la fila ni el interruptor aunque `uiautomator` sí.
4. **El instalador cierra la app al reemplazarla**, y con ella el servicio de accesibilidad: lo que viene después ("Abrir")
   lo retoma el servicio al reconectarse (el "rato de actuación" se guarda en disco), y el aviso de "ya está actualizada"
   lo dice lamb al abrirse (compara la versión guardada con la actual).
5. **Se usa el SDK directamente**, no el plugin de Flutter `firebase_app_distribution` (comunidad): el plugin es una
   capa de tres llamadas sin progreso ni versión, y arrastra dos apaños de compilación (sabores `production/staging` y `compileSdk`).
   Con las dependencias `firebase-appdistribution-api` + `firebase-appdistribution` (16.0.0-beta14) compila sin más.

### Pendiente / sin verificar

- **Iniciar sesión con Google** desde un navegador que no devuelve a la app (**Samsung Internet**, el de este Samsung): la
  página de Firebase dice "Success" pero no salta a lamb, así que el SDK no se entera. En las pruebas se hizo el salto a
  mano (`adb`). lamb ahora lo hace sola al volver, pero **no está verificado**; se verá en la próxima versión. Con
  Chrome sin probar.
- Esta función **no está en la 1.0.0+5**: el primer salto a una versión que la lleve hay que hacerlo con App Tester.
- Datos conservados tras actualizar, y la prueba en el teléfono del usuario real.
- El SDK es **beta**; no debe ir en una app de Google Play.

## Actualizar (hipótesis de partida, antes de la prueba)

Hipótesis a verificar con una segunda versión:
- ¿App Tester avisa con una notificación? ¿Y el correo? (el usuario denegó las notificaciones
  del navegador, no las de App Tester).
- ¿La actualización se instala encima sin pedir otra vez los ajustes restringidos ni desactivar el
  servicio de accesibilidad? (Instalar encima con la misma firma no debería desactivarlo.)
- ¿Se conservan los datos (contactos recientes, ajustes)?
- ¿Cuántos toques necesita un familiar para actualizar?
- Valorar un **aviso de "hay versión nueva" dentro de lamb** (BACKLOG 12).


## iOS: compilar y distribuir

**Compilar (verificado en iPhone 15 Pro, iOS 27, 26 dic 2026):** `flutter build ios --release --device-id <UDID>` y `xcrun devicectl device install app --device <UDID> build/ios/iphoneos/Runner.app`; abrir con `xcrun devicectl device process launch --device <UDID> --console com.accessibilityapp.lamb`. Necesita Swift Package Manager activado (`pubspec.yaml`): ML Kit solo lo admite. La primera vez la app instalada pide **confiar en el perfil** del desarrollador: Ajustes → General → VPN y gestión de dispositivos → tu cuenta → Confiar (y Modo desarrollador activado).

**La compilación *debug* se cierra al abrir** (`dyld: Symbol not found: _FIRFirestoreErrorDomain`, `FirebaseFirestoreInternal.framework` sale vacío con Swift Package Manager y Firebase iOS SDK 11.15). La *release* funciona, así que para probar en el iPhone usa `--release`. Pendiente de investigar si hace falta para depurar (`flutter run` en iOS).

**Qué no funciona en iOS (se acepta):** compartir pantalla, control remoto, accesibilidad (WhatsApp, actualizar, datos móviles) y el registro de uso a Firestore (Firebase sin configurar para iOS: la app sigue sin él).

**Distribuir a testers (sin verificar, hace falta lo siguiente):**
1. **Apple Developer Program** (de pago). Con una cuenta gratuita la app solo vive 7 días en un teléfono conectado y no se puede distribuir.
2. Registrar el **UDID** de cada iPhone de prueba en el portal de Apple (o los testers se registran desde Firebase App Distribution) y crear un perfil **Ad Hoc**.
3. Registrar la app iOS en Firebase (`flutterfire configure`): crea `GoogleService-Info.plist` y completa `firebase_options.dart`.
4. `flutter build ipa --export-method ad-hoc` y `firebase appdistribution:distribute build/ios/ipa/*.ipa --app <ID de la app iOS> --groups family --release-notes "..."`.
La alternativa es **TestFlight** (también requiere la cuenta de pago, sin UDIDs).
