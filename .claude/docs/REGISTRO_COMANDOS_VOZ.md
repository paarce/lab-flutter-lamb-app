# Registro de comandos de voz

Para la fase de pruebas: saber **qué se pide por voz, si se entiende y si funciona**, con o
sin internet. Así se distingue "el contacto no existe" de "somos demasiado estrictos
comparando nombres", o ver qué frases (como "resetea los datos móviles") no le salen
naturales al usuario.

## Qué se registra (por cada petición de voz)

| Campo | Valores | Para qué sirve |
|---|---|---|
| `transcript` | Lo que se transcribió, tal cual | Ver qué dijo (y cómo lo oyó el motor). Vacío si no se oyó nada |
| `online` | `true` / `false` | Si había internet al hablar |
| `engine` | `elevenlabs` / `on_device` | Quién transcribió: la nube o la voz del teléfono |
| `parsedBy` | `local` / `llm` / `none` | Quién interpretó: palabras clave, la IA de respaldo, o nadie. Las frases `llm` **no** funcionan sin internet: candidatas a añadir al parser local |
| `command` | `getTime`, `openWhatsApp`, `unknown`, `none`… | Qué entendió |
| `outcome` | `success` / `notUnderstood` / `failed` | Resultado |
| `reason` | ver abajo | Motivo del fallo (o dato útil si fue bien) |
| `durationMs` | ms | Desde que suelta el botón hasta que termina |
| `at` | fecha UTC | Cuándo |
| `installId` | 24 caracteres al azar | Separa a cada tester. No identifica a nadie |
| `appVersion` | `1.0.0+13` | Con qué versión de la app pasó (desde la +13). Opcional: sin ella el registro llega igual |

Solo la **voz**: las pulsaciones de los botones del menú no se registran.

### Valores de `reason`
- **Fallos:** `contact_not_found` (no está en la agenda ni tras recargarla), `contacts_permission`,
  `whatsapp_error`, `stt_unavailable` (no se pudo conectar con la voz en la nube),
  `on_device_unavailable`, `offline_notice` (pulsó sin internet: solo se le avisó),
  `offline_no_voice` (sin internet y sin voz del teléfono), `exception`, y los de datos
  móviles (`tileNotFound`, `toggleFailed`, `serviceOff`, `leftOff`…).
- **No entendido:** `unknown`, `conversation_rejected`, `no_transcript` (soltó sin decir nada).
- **Contactos por sonido:** `first_name_only` (no estaba el apellido: se ofreció el nombre de pila), `unsure_match` (se parecía pero no sonaba igual: preguntó), `ambiguous`, `multiple_numbers`.
- **Voz del teléfono (sin internet), con detalle tras los dos puntos:** `on_device_unavailable:error_language_unavailable`, `on_device_unavailable:error_audio`, `offline_no_voice:no_spanish_locale`, `offline_no_voice:init_failed`... `no_spanish_locale` o `*language*` = falta el paquete de español sin conexión.
- **Éxito con dato:** `ambiguous` (varios contactos: se le llevó a elegir), `multiple_numbers`.

## Dónde se guarda
- **En el teléfono, siempre:** los últimos **500** (caja Hive `voice_log`).
- **En Firestore, solo si quien ayuda lo activa:** colección `voice_logs`. Interruptor
  **Estado del teléfono → Registro de comandos de voz → "Enviar el registro para las pruebas"**.
  Apagado por defecto. Al encenderlo se envía también lo que ya estaba guardado (una sola vez).
  Sin internet, Firestore guarda la escritura y la envía al volver la conexión.
- La propia pantalla muestra cuántos hay guardados y los **últimos 5**.

## Reglas de Firestore (hay que pegarlas en la consola)
Añade este bloque dentro de `match /databases/{database}/documents { ... }`, junto a las
reglas que ya tengas (por ejemplo las de `remote_sessions`). Permite **crear** registros con
la forma esperada y **nadie puede leerlos desde la app**; tú los lees desde la consola de
Firebase (la consola no pasa por las reglas):

```
match /voice_logs/{logId} {
  allow create: if request.resource.data.keys().hasOnly([
        'at', 'transcript', 'online', 'engine', 'parsedBy', 'command',
        'outcome', 'reason', 'durationMs', 'installId', 'receivedAt', 'appVersion'
      ])
      && (!('appVersion' in request.resource.data)
          || (request.resource.data.appVersion is string
              && request.resource.data.appVersion.size() <= 20))
      && request.resource.data.transcript is string
      && request.resource.data.transcript.size() <= 300
      && request.resource.data.installId is string
      && request.resource.data.installId.size() == 24;
  allow read, update, delete: if false;
}
```
Mientras las reglas actuales sigan abiertas (hasta ~15 ene 2027) la subida también
funcionaría, pero conviene dejar esto puesto cuanto antes.

## Cómo revisarlo
Firebase Console → Firestore → `voice_logs`. Filtros útiles:
- `outcome != success` ordenado por `at`: lo que falla o no se entiende.
- `reason == contact_not_found`: mirar el `transcript` y comparar con la agenda (¿nombre mal oído o contacto inexistente?).
- `parsedBy == llm`: frases que solo funcionaron gracias a la IA → añadirlas al parser local.
- `online == false`: cómo se comporta la voz del teléfono sin internet.
- `command == unknown`: frases que la gente dice y no tenemos → ¿nuevo comando o sinónimo?

Pásame las frases y los motivos y ajusto el parser.

## Privacidad
- Lo que el usuario dice **puede incluir nombres de familiares**. Por eso la subida es opcional,
  está apagada de serie y se explica en la pantalla donde se activa.
- El `installId` es aleatorio, se genera en el teléfono y no se relaciona con ninguna cuenta.
- Declaración de privacidad actualizada en `CLAUDE.md` (sección Google Play).
- Antes de repartir la app a testers, hay que **decirles** que existe y pedirles que lo acepten.
- Para borrar los datos de un tester: filtrar por su `installId` en la consola y eliminar.

## Pendiente
- Exportar los registros a un archivo (CSV) para analizarlos fuera de la consola.
- Fecha de caducidad automática de los registros (TTL de Firestore) si se mantiene mucho tiempo.


## Estadísticas de uso (Firebase Analytics + Crashlytics)

El mismo interruptor del registro de uso enciende también las estadísticas. Se ven en la
**consola de Firebase → Analytics** (eventos, *DebugView* en directo, *Explorador de usuarios*
con el identificador de 24 caracteres) y **Crashlytics** (cierres inesperados). No usan
Firestore.

| Evento | Parámetros | Qué cuenta |
|---|---|---|
| `feature_used` | `area`, `feature`, `source` (button / voice) | **Cada función que se usa**, por botón o por voz. Es el evento para "¿se usa esto?". Áreas: `telefono`, `salud`, `whatsapp`, `informacion`, `asistencia`, `actualizar`. Funciones (`FeatureCatalog`): `volumen_subir`, `volumen_bajar`, `datos_moviles_reiniciar`, `contraste`, `salud_medicina`, `salud_informe`, `salud_fotos_guardadas`, `whatsapp_sin_leer`, `compartir_pantalla`... |
| `health_read` | `subject` (medicine / document), `result`, `detail` | Resultado de cada lectura de Salud: `ok`, `unreadable` (detail: blurry, dark...), `basic_ai_failed` (la IA falló y leyó el teléfono; detail: código), `basic_no_internet`, `no_text`, `failed`. Sin el texto leído |
| `health_action` | `subject`, `action` (save / question / read_online), `ok` | Qué se hace tras una lectura |
| `screen_view` | `firebase_screen` | Pantallas abiertas. Cada submenú con su nombre: `Menu_Asistencia`, `Menu_Informacion`, `Menu_WhatsApp`, `Menu_Configuracion`, `Menu_Salud`; el resto por su clase (`HealthReaderScreen`, `GuidedCameraScreen`...) |
| `voice_result` | `command`, `outcome`, `reason`, `parsed_by`, `online`, `engine` | Petición de voz (sin transcripción): cómo salió, no qué función es |
| `llm_call` | `use` (voice / vision), `model`, `input_tokens`, `output_tokens`, `ok`, `error` | Cada llamada a la IA (Gemini). Sin contenido |
| `app_error` | `category`, `code`, `service` | Error mostrado al usuario |
| `phone_health` | `accessibility`, `microphone`, `contacts`... (1/0) | Permisos al abrir (una vez por arranque) |
| `app_exception` | (automático de Crashlytics) | Cierres y errores recogidos por Crashlytics. **Ojo:** incluye los de las pruebas con cierres provocados |

> `menu_command` desapareció: `feature_used` con `source=button` lo sustituye.

### Registrar los parámetros para verlos en los informes (una vez)
Analytics cuenta los eventos, pero **no desglosa por parámetro** hasta registrarlo. En Analytics →
**Administrar → Definiciones personalizadas → Dimensiones personalizadas → Crear**, con ámbito **Evento**, una por parámetro
(nombre = parámetro): `feature`, `area`, `source`, `result`, `subject`, `action`, `use`. Pasadas unas horas se ve en
**Explorar** (por ejemplo: filas = `feature`, valores = número de eventos y usuarios). Solo cuenta desde que se registran.

### Consultarlo con BigQuery (sin registrar nada, con todo el histórico)
Firebase → Integraciones → **BigQuery** → Vincular (exportación diaria, gratis a este volumen). Desde el día siguiente:
```sql
SELECT (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'feature') AS funcion,
       (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'source') AS origen,
       COUNT(*) AS veces, COUNT(DISTINCT user_id) AS usuarios
FROM `lamb-dev-36c91.analytics_571751208.events_*`
WHERE event_name = 'feature_used'
GROUP BY funcion, origen ORDER BY veces DESC;
```

Para ver los parámetros en los informes de la consola hay que registrarlos como *dimensiones
personalizadas* (Analytics → Definiciones personalizadas); en *DebugView* se ven siempre.
Ver en directo: `adb shell setprop debug.firebase.analytics.app com.accessibilityapp.lamb`.
Si el interruptor está apagado, no se envía nada (ni siquiera `first_open`).


## Analizar los registros de un usuario
La app no puede leer `voice_logs` (las reglas lo impiden): se leen con una cuenta de administrador. Con la sesión de la CLI de Firebase se puede pedir a la API de Firestore (`runQuery` filtrando por `installId`, el código de 24 caracteres del usuario) y volcar a un JSON local. Es solo lectura.

**Privacidad:** los registros contienen lo que se dijo, incluidos **nombres reales de los contactos de esa persona**. El volcado se analiza en local y **no se sube al repositorio**: ni los JSON, ni frases reales con nombres en tests, documentos o PR. Para los tests se usan nombres inventados con los mismos sonidos (Gilbert/Gilberd, Laura 10/Laura Diez, Beatriz Ahumada...).
