# Funcionalidad 5.1: Contactos del dispositivo para WhatsApp

**Estado:** Implementada. Pendiente: pruebas manuales en Android e iPhone.
**Sustituye a:** el alta manual de contactos de la Funcionalidad 5 (formulario con nombre y teléfono tecleado).

## 1. Qué hace

La app **lee la agenda del teléfono** y saca de ahí el número para abrir el chat de WhatsApp. El usuario no teclea números.

| Acción | Cómo |
|---|---|
| Chat por **voz** | *"chat de María"*, *"hablar con Juan"*, *"mensaje a Pedro"* |
| Chat por **botones** | 3 · WhatsApp → 2 · Mis contactos → un **reciente**, o **Buscar en mis contactos** y tocar el contacto |
| **Recientes** (los 8 últimos) | **Se llenan solos**: cada chat que se abre desde la app queda anotado. Mantener pulsado uno → quitarlo de la lista |

**Por qué recientes automáticos y no favoritos manuales.** El usuario tipo tiene problemas de visión: teclear nombres o números, o gestionar una lista, es justo lo que no puede hacer. Por eso **no hay que guardar nada**: se abre un chat y la próxima vez aparece arriba. Se probó la idea de favoritos manuales y se descartó.

## 2. Reglas

**Permiso de contactos: una sola vez.**
- Se pide al entrar en *Mis contactos* (o al usar la búsqueda), no al abrir la app.
- Antes del diálogo del sistema se muestra una explicación y un botón grande: *"Para abrir el chat de tus contactos necesito ver tu agenda. Los contactos no salen del teléfono."*
- Si se concede, no vuelve a aparecer. Si se deniega para siempre, se ofrece **Abrir Ajustes** y **Ya lo activé**; no se insiste.
- Por **voz** nunca se muestra el diálogo: si falta el permiso, la app lo explica y lleva a *Mis contactos*, que lo pide.
- iOS 18+: el usuario puede compartir **solo algunos** contactos (acceso limitado). La app lo avisa.

**Qué número se usa** (`DeviceContact.autoPhone`):
1. Si el contacto tiene **un único móvil** → ese, sin preguntar.
2. Si no tiene móvil y tiene **un único número** → ese.
3. En cualquier otro caso (varios móviles, o varios números y ningún móvil) → **se pregunta** en un modal pensado para baja visión (`PhoneChoiceSheet`). Si hay varios móviles se ofrecen solo los móviles.

**El modal de elegir número:**
- Cada número es un **botón numerado (1, 2, 3...) y de un color distinto**, con el número tal como está en la agenda y debajo su tipo (Casa, Trabajo).
- **No hay botón "Cancelar"**. Se cierra con: tocar fuera; el **botón Atrás o el gesto de volver de Android**; o **deslizar desde el borde izquierdo hacia la derecha** (el gesto de volver de iOS). iOS solo ofrece ese gesto a las pantallas, no a los paneles emergentes, así que el panel es una ruta propia (`showGeneralDialog`) con su propia zona de gesto en el borde.
- Un botón **gris, sin número**, *Escuchar opciones*, **fijo en la parte de abajo** (solo se desplazan el título y las opciones, así que siempre está a mano aunque haya muchos números), lee en voz alta las opciones en orden ("Opción 1, Casa, 9 1 2 3 4 5 6 7 8…"), dígito a dígito. También se leen **solas al abrir**, salvo con TalkBack activo. Al cerrar, se corta la voz.
- Los botones con texto de dos líneas **ya no se cortan**: `AccessibleButton` tenía una altura fija de 80 dp; ahora es un mínimo de 80 dp y crece con el texto (importante con la letra grande del sistema).

Un número se considera móvil si la **etiqueta** de la agenda lo dice (Móvil, iPhone, Trabajo móvil) **o** si por su **rango** lo es (en Venezuela, 412, 414, 416, 424 y 426).

**Formato del número.** La agenda guarda `0414 123 4567`, `414 1234567`, `+58 414…` o `0058414…`. Todo se normaliza a formato internacional con `phone_numbers_parser`:
- **País por defecto: Venezuela (+58)**, para los números sin prefijo. Es **fijo** (`PhoneNormalizer.defaultRegion`) y no depende del idioma del teléfono: un móvil en español de España o en inglés interpretaría los `0414…` como números de otro país y esos contactos desaparecerían.
- **Se quita el "0" de marcación nacional:** `0414 123 4567` → `+584141234567` (sin ese 0 en medio, WhatsApp no encuentra el número). Vale para 0412, 0414, 0416, 0424 y 0426, y para fijos (`0212 …`).
- Un número con **otro prefijo** (`+34…`, `+57…`) lo conserva.
- Un número que no sea válido (por ejemplo, 7 dígitos sin código de área) se **descarta**, no se adivina.
- Para usar la app en otra región, cambiar `PhoneNormalizer.defaultRegion`.
*(El código anterior suponía México, +52, para cualquier número sin prefijo.)*

**Voz: "chat de María".**
1. Se busca primero entre los **recientes**.
2. Si no está, se busca en **toda la agenda** (sin importar mayúsculas ni acentos: "maria" encuentra "María").
3. - Un contacto con número claro → abre el chat.
   - Varios contactos, o un contacto que necesita elegir número → abre la búsqueda ya filtrada, y lo dice: *"Encontré 3 contactos. Elige uno."*
   - Ninguno → *"No encontré a Pedro en tus contactos."* (también visible en pantalla).

**Aspecto de las listas (baja visión).** Los recientes y los resultados de la búsqueda son los **mismos botones numerados del menú**: botón grande (≥ 100 dp), **número** (1 = el más reciente), icono y nombre en 28 sp, con el teléfono debajo. Cada posición tiene **un color distinto** (8 colores oscuros que se repiten en ciclo, y nunca dos vecinos iguales), con texto blanco (contraste ≥ 4,5:1). En alto contraste: negro con borde blanco y texto amarillo. Los colores salen de `AppColors.contactColors`, el único sitio donde cambiarlos.

## 3. Privacidad

- La agenda se lee **en memoria** y no se guarda ni sale del dispositivo.
- Lo único que se guarda (en el dispositivo, con Hive) son los **8 chats recientes**: identificador del contacto, nombre, número normalizado y fecha del último chat abierto desde la app.
- La declaración de Google Play de `CLAUDE.md` ya lo recoge.

## 4. Arquitectura

| Archivo | Responsabilidad |
|---|---|
| `lib/services/device_contacts_service.dart` | `DeviceContactsService` (interfaz) y su implementación con `flutter_contacts`: permiso, lectura, normalización |
| `lib/providers/device_contacts_provider.dart` | Permiso, carga en memoria y búsqueda sin acentos |
| `lib/models/device_contact.dart` | `DeviceContact` / `DevicePhone` y la regla de qué número usar |
| `lib/utils/phone_normalizer.dart` | Número → formato internacional; detección de móvil |
| `lib/providers/contacts_provider.dart` | Recientes: `recordChatOpened` (anota, ordena, limita a 8) y `deleteContact` |
| `lib/screens/whatsapp_screen.dart` | Mis contactos: recientes y acceso a la búsqueda |
| `lib/screens/contact_search_screen.dart` | Búsqueda en la agenda; tocar un contacto abre su chat (pregunta el número solo si hace falta) |
| `lib/widgets/contacts_permission_prompt.dart` | Explicación y botones de permiso |
| `lib/widgets/numbered_menu_button.dart` | Botón numerado de cada contacto (con teléfono y pulsación larga) |
| `lib/providers/voice_command_provider.dart` | `_openFromDeviceContacts`: "chat de María" |

**Android:** `READ_CONTACTS`. **iOS:** `NSContactsUsageDescription`.
Paquetes: `flutter_contacts` (MIT) y `phone_numbers_parser`.

## 5. Tests

| Test | Cubre |
|---|---|
| `test/utils/phone_normalizer_test.dart` | Formatos de número, Venezuela por defecto (0414 → +58414, sin el 0), operadores móviles, fijos, otros prefijos, números inválidos |
| `test/models/device_contact_test.dart` | Qué número se usa y cuándo se pregunta |
| `test/providers/device_contacts_provider_test.dart` | Permiso (una vez, denegado, para siempre, limitado, concedido en Ajustes) y búsqueda |
| `test/providers/contacts_provider_recents_test.dart` | Orden por recientes, sin duplicados, límite de 8 (se expulsa el más antiguo), datos antiguos, fallo de guardado |
| `test/screens/whatsapp_contacts_test.dart` | Explicación de permiso, lista de recientes, búsqueda, modal de elegir número (numerado, sin Cancelar, lectura en voz alta, TalkBack), chat abierto = reciente, chat fallido no se anota |
| `test/widgets/accessible_button_test.dart` | Un texto de dos líneas con letra grande no se corta (el test falla con la altura fija antigua) |
| `test/screens/home_screen_test.dart` | Voz: contacto único, ambiguo, varios números, sin resultados, sin permiso, recientes primero, chat por voz queda anotado |

## 6. Casos de prueba manuales

**Prerequisito:** WhatsApp instalado y con sesión, y contactos reales en la agenda (idealmente: uno con un solo móvil, uno con móvil y fijo, uno con dos fijos y ninguno móvil, y dos con el mismo nombre de pila).

| ID | Prioridad | Caso | Resultado esperado |
|---|---|---|---|
| G1 | P0 | Primera vez en **3 → 2 Mis contactos** | Explicación y botón *Permitir ver contactos*. **Sin** diálogo del sistema todavía |
| G2 | P0 | Pulsar el botón y aceptar | Diálogo del sistema; después aparecen *Recientes* y *Buscar en mis contactos*. No se vuelve a pedir |
| G3 | P0 | Rechazar el permiso | Se queda la explicación. Tras denegar para siempre: *Abrir Ajustes* y *Ya lo activé* |
| G4 | P0 | Buscar un contacto con un solo móvil y **tocarlo** | Abre **ese chat** en WhatsApp directamente, sin menús intermedios |
| G5 | P0 | Contacto con móvil **y** fijo | Se usa el móvil sin preguntar |
| G6 | P0 | Contacto con dos fijos y ningún móvil | Modal con los números **numerados y de colores distintos**, sin botón Cancelar, y un botón gris *Escuchar opciones*. Se leen solos al abrir. Se cierra sin abrir nada con: tocar fuera, **botón Atrás / gesto de volver (Android)** y **deslizar desde el borde izquierdo (iPhone)**. Elegir uno abre ese chat |
| G6b | P0 | Con la **letra del sistema al máximo**: ver un botón con dos líneas | La segunda línea se ve entera (no se corta) |
| G7 | P0 | Contacto con número **sin prefijo** de país y con 0 inicial (`0414 123 4567`) | El chat se abre con el número correcto, `+58 414 123 4567`, sin el 0 |
| G7b | P0 | Con el móvil en **español de España** o en **inglés**, repetir G7 | Funciona igual (el país no depende del idioma) |
| G8 | P0 | Búsqueda sin acentos: escribir `maria` | Encuentra "María…" |
| G9 | P0 | Abrir el chat de un contacto y volver a **Mis contactos** | Ese contacto aparece **arriba en Recientes**, sin haber guardado nada |
| G9b | P1 | Cerrar la app del todo y volver a abrirla | Los recientes siguen ahí |
| G10 | P1 | Abrir de nuevo un contacto que ya está en Recientes | Sube al principio, **sin duplicarse** |
| G11 | P1 | Mantener pulsado un reciente → **Quitar** | Desaparece de la lista; sigue en la agenda del teléfono |
| G12 | P1 | Abrir el chat de 9 contactos distintos | Solo quedan **8**; desaparece el más antiguo |
| G12b | P1 | Un chat que falla (por ejemplo, sin WhatsApp) | **No** se anota como reciente |
| G13 | P0 | Voz: *"chat de [reciente]"* | Abre su chat y lo sube al principio |
| G14 | P0 | Voz: *"chat de [contacto que no está en Recientes]"* | Lo encuentra en la agenda y abre su chat |
| G15 | P0 | Voz: nombre que coincide con **varios** contactos | Dice *"Encontré N contactos. Elige uno."* y abre la búsqueda filtrada |
| G16 | P1 | Voz: nombre que no existe | *"No encontré a X en tus contactos."* |
| G17 | P1 | Voz sin el permiso concedido | Lo explica y lleva a *Mis contactos*; no muestra el diálogo del sistema |
| G18 | P1 | iOS 18+: compartir solo algunos contactos | La app avisa de que solo ve los compartidos |
| G19 | P1 | TalkBack | Cada contacto se anuncia como "Opción 1, nombre", con sugerencia |
| G20 | P0 | Vista de la lista de Recientes y de la búsqueda con el usuario real | Distingue cada contacto: botón grande, número y color distinto. Anotar qué colores le cuestan (se cambian en `AppColors.contactColors`) |
