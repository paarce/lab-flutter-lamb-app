# Funcionalidad 3.1: Menú principal numerado

**Estado:** Implementada. Pendiente: pruebas manuales en dispositivo con TalkBack.
**Plataforma:** Android 7.0+ (API 24+)

---

## 1. Qué es y por qué

La pantalla principal es una lista de **opciones grandes y numeradas**, como el menú de una centralita telefónica ("pulse 1, pulse 2"). Cada opción abre un submenú, también numerado. Abajo, fijo en todas las pantallas, está el botón **"Mantén presionado para hablar"**.

El motivo es poder **guiar al usuario** de forma sencilla, también por teléfono: *"toca 1 y luego 3"* lleva siempre al tutorial. Los números no cambian de sitio.

## 2. Mapa del menú

| Ruta | Opción | Comando de voz equivalente |
|---|---|---|
| **1** | **Asistencia** | |
| 1 → 1 | **Ponme al día** (saludo, hora y fecha) | "ponme al día" (también "buenos días", "empezar el día") |
| 1 → 2 | Compartir pantalla | "compartir pantalla" |
| 1 → 3 | Tutorial | "tutorial" |
| 1 → 4 | Leer mis fotos | "leer mis fotos" |
| 1 → 5 | **Buscar en YouTube** (pregunta qué buscar; con la frase ya dicha abre YouTube con esa búsqueda) | "busca en YouTube recetas de arepas" |

> **Cambio del 13 dic 2026:** "Ponme al día" es la **primera** opción de Asistencia (es lo primero que se hará cada día). Las demás bajaron un número: compartir pantalla era 1 → 1 y ahora es 1 → 2; el tutorial era 1 → 2 y ahora 1 → 3; leer mis fotos era 1 → 3 y ahora 1 → 4. Quien ya conociera los números antiguos debe saberlo (y quien explique el tutorial por teléfono: *"toca 1 y luego 3"*).
| **2** | **Información** | |
| 2 → 1 | Qué hora es | "qué hora es" |
| 2 → 2 | Qué día es hoy | "qué día es hoy" |
| 2 → 3 | Batería | "cuánta batería tengo" |
| 2 → 4 | Qué puedo decir | "comandos disponibles" |
| **3** | **WhatsApp** | |
| 3 → 1 | Abrir WhatsApp | "abrir WhatsApp" |
| 3 → 2 | Mis contactos (chats recientes y búsqueda en la agenda del teléfono) | "mis contactos". Además, sin botón: "chat de María", "hablar con Juan", "mensaje a Pedro" abren el chat de ese contacto (ver [FUNCIONALIDAD_5.1](./FUNCIONALIDAD_5.1_CONTACTOS_DEL_DISPOSITIVO.md)) |
| 3 → 3 | **Chats sin leer** (abre WhatsApp unos segundos y dice de qué chats hay mensajes sin leer hoy; ver [FUNCIONALIDAD_14](./manual-test-cases/FUNCIONALIDAD_14_CHATS_SIN_LEER.md)) | "chats sin leer", "quién me ha escrito" |
| 3 → 4 | **WhatsApp con todos los chats** (abre WhatsApp y deja el filtro "Todos"; arregla un filtro olvidado) | "abre WhatsApp todos" |
| **4** | **Configuración** | |
| 4 → 1 | **Reiniciar datos móviles** (apaga y vuelve a encender los datos para recuperar la señal; ver [FUNCIONALIDAD_9](./manual-test-cases/FUNCIONALIDAD_9_REINICIAR_DATOS_MOVILES.md)) | "resetea los datos móviles" |
| 4 → 2 | Volumen de la voz: **Bajar** / **Subir** | "bajar volumen" / "subir volumen" |
| 4 → 3 | Volumen máximo | "volumen al máximo" |
| 4 → 4 | Silencio (deja la voz al 10 %) | "silencio" |
| 4 → 5 | Alto contraste | "alto contraste" |
| 4 → 6 | Velocidad de la voz: **Más lenta** / **Más rápida** | "habla más despacio" / "habla más rápido" |

| **5** | **Salud** (nueva el 13 dic 2026; ver [FUNCIONALIDAD_13](./FUNCIONALIDAD_13_SALUD.md)) | |
| 5 → 1 | **Leer informe o receta** (cámara guiada + lectura con IA) | "lee el informe", "lee la receta" |
| 5 → 2 | **Leer medicina** (caja, frasco, blíster, jarabe, gotas) | "qué medicina es esta", "qué pastilla es" |
| 5 → 3 | **Mis fotos de salud** (las guardadas con "Guardar", en el lector de fotos) | "mis fotos de salud", "mis medicinas", "mis recetas" |

> **Cambio del 13 dic 2026:** nueva opción **5 · Salud**, al final del menú principal: no cambia ningún número de los que ya se conocían.

> **Cambio del 12 dic 2026:** "Reiniciar datos móviles" pasó a ser la **primera** opción de Configuración (es algo que pasa a menudo y debe ser lo más accesible). Las demás bajaron un número: el volumen, que era 4 → 1, ahora es 4 → 2, etc. Quien ya conociera los números antiguos debe saberlo.

Solo por voz, sin botón: *"cancelar"*, *"gracias"*, *"adiós"*, *"volumen al 50 por ciento"*.

> **Para familiares:** guarda esta tabla. Para ayudar por teléfono basta con decir *"toca el 4 y luego el 1"* (reiniciar datos móviles).

## 3. Diseño

### Cómo cambiar colores y espaciados

Hay **un solo sitio para cada cosa**; no hay colores ni medidas sueltas en el menú:

| Qué cambiar | Archivo |
|---|---|
| **Colores** (categorías, botón de voz, temas estándar y alto contraste) | `lib/config/app_colors.dart` → `AppColors` |
| **Espaciados** (entre opciones, bajo la cabecera, márgenes) | `lib/config/menu_layout.dart` → `MenuLayout` |

Tras cambiar un color, ejecuta `flutter test test/models/home_menu_test.dart`: comprueba que cada pareja texto/fondo de `AppColors.contrastPairs` sigue por encima de 4,5:1 (WCAG AA) y dice cuál falla y con qué contraste. Si añades una pareja nueva, añádela también a esa lista.

Los colores de los widgets de otras pantallas (control remoto, lector de fotos...) aún no salen de `AppColors`; el menú, el botón de voz y los dos temas sí.

### Botones
- Ancho completo, **mínimo 100 dp de alto** (botones de fila: 84 dp).
- **Separación entre opciones: 28 dp** (`MenuLayout.optionGap`; antes 16).
- A la izquierda, un **círculo con el número** (34 sp); después el icono y el texto (28 sp).
- **Un color por categoría**, oscuro y con texto blanco. Cada submenú usa el color de su categoría.

| Categoría | Color | Contraste con blanco |
|---|---|---|
| Asistencia | Azul `#1565C0` | 5,75:1 |
| Información | Naranja oscuro `#BF360C` | 5,6:1 |
| WhatsApp | Verde `#1B5E20` | 7,9:1 |
| Configuración | Morado `#6A1B9A` | 9,4:1 |
| Salud | Rosa oscuro (frambuesa) `#AD1457` | 7,0:1 |
| Botón "Volver" | Gris azulado `#37474F` | 9,7:1 |

- **El color nunca va solo:** siempre hay número, icono y texto. Un test (`test/models/home_menu_test.dart`) falla si un color baja de 4,5:1 (WCAG 2.1 AA).
- **Alto contraste:** fondo negro, borde blanco de 4 dp, número y texto amarillos.
- **Vibración** al poner el dedo (paquete `haptic_feedback`, compatible con Samsung).

### Cabecera
- **Pantalla principal:** sin barra superior. Muestra el título **"¿Qué necesitas?"**. Antes había un botón "Volver" que no llevaba a ningún sitio.
- **Submenús:** botón **"← Volver"** grande con texto (80 dp), en lugar de una flecha pequeña. Debajo, el título con el número: **"[1] Asistencia"**.
- **Resto de la app:** la barra superior del tema estándar ahora es azul oscuro con texto blanco. Antes solo definía texto blanco sin fondo, y Material 3 ponía su fondo claro: quedaba blanco sobre blanco.

### Voz
- Al entrar en un submenú, si **TalkBack no está activo**, la app lee su contenido: *"Asistencia. Hay 3 opciones. Opción 1, compartir pantalla. Opción 2, tutorial. Opción 3, leer mis fotos."* Cada número lleva delante la palabra "Opción": dicho en voz alta, un "1" suelto tras una pausa se oye pegado a la frase anterior y parece que el número va detrás de la opción Con TalkBack no lo hace, porque el lector de pantalla ya lo anuncia.
- Tocar una opción corta lo que se esté leyendo.
- **Hora, fecha, batería, volumen y contraste** se dicen en voz alta y además **se muestran en grande** encima del botón de voz.
- El **tutorial** y los listados *"comandos de…"* se generan desde el menú, así que siempre coinciden con los números de la pantalla.

### TalkBack
- Las opciones se anuncian como **"Opción 1, Asistencia"**, con una sugerencia de lo que contienen: *"Toca dos veces para ver: compartir pantalla, tutorial y leer mis fotos"*.
- El orden de lectura es el de los números.
- La fila de volumen tiene dos botones: **"Bajar volumen"** y **"Subir volumen"**.

## 4. Comportamientos que cambian

| Antes | Ahora | Por qué |
|---|---|---|
| "Abrir WhatsApp" solo decía "Abriendo WhatsApp" | Abre WhatsApp de verdad. Si no está instalado, muestra un diálogo accesible | El canal nativo existía pero nadie lo llamaba. Además faltaba declarar `com.whatsapp` en `<queries>` del manifiesto: sin eso, en Android 11+ siempre parecería no instalado |
| *"Abrir chat de María"* decía "Abriendo chat de María" | Dice *"Abriendo WhatsApp. Busca el chat de María."* | Todavía no se puede abrir un chat concreto: no prometerlo |
| "Silencio" ponía la voz al 0 % | La deja al **10 %** | Sin voz, el usuario no oye ninguna confirmación |
| "Bajar volumen" podía llegar a 0 % | Se detiene en el 10 % y avisa | Mismo motivo |
| Con la app hablando, el botón de voz ignoraba el toque | Corta la voz y empieza a escuchar | Al entrar en un submenú la app lee su contenido; no hay que esperar a que termine |

## 5. Arquitectura

```
HomeScreen ──► MenuScaffold (lista + respuesta visible + VoiceCommandButton fijo)
   │              └─ NumberedMenuButton × 4 (categorías)
   └─► MenuCategoryScreen (por categoría)
          └─ MenuScaffold
               ├─ Volver + título numerado
               └─ NumberedMenuButton / NumberedMenuActionRow
                        └─► VoiceCommandProvider.runCommand(CommandType)
                                 (misma lógica que el comando de voz)
```

| Archivo | Responsabilidad |
|---|---|
| `lib/config/app_colors.dart` | **Paleta única**: colores del menú, botón de voz y temas, más la lista de parejas que comprueba el test de contraste |
| `lib/config/menu_layout.dart` | **Medidas únicas** del menú: separaciones y márgenes |
| `lib/models/home_menu.dart` | **Fuente única del menú**: opciones, colores, textos hablados (resumen, tutorial, "comandos de…"), ruta a un comando ("toca 1 y luego 3") |
| `lib/screens/home_screen.dart` | Pantalla principal. Sustituye a `voice_command_screen.dart` |
| `lib/screens/menu_category_screen.dart` | Submenú: Volver, título, opciones, lectura al entrar |
| `lib/widgets/menu_scaffold.dart` | Estructura común, respuesta visible y errores de comandos con `ErrorHandlerService` |
| `lib/widgets/numbered_menu_button.dart` | Botón numerado y fila de varias acciones |
| `lib/widgets/voice_command_button.dart` | Botón fijo "Mantén presionado para hablar" y estado de la escucha |
| `lib/utils/app_haptics.dart` | Vibración que funciona en Samsung y nunca rompe la app |
| `lib/providers/voice_command_provider.dart` | `runCommand`, `lastResponse`, `takePendingError`, volumen mínimo, WhatsApp real |

**Añadir una opción** (por ejemplo, en WhatsApp): una entrada más en `HomeMenu.categories`. El botón, el número, la lectura al entrar, el tutorial y el listado de comandos se actualizan solos. Si necesita un comando nuevo, se añade a `CommandType` y a `_executeCommand`.

## 6. Tests

| Test | Cubre |
|---|---|
| `test/models/home_menu_test.dart` | Estructura acordada, comandos sin repetir, contraste de colores y de la barra superior, textos hablados, `pathTo` |
| `test/screens/home_screen_test.dart` | Las 4 opciones, sin barra ni "Volver" en la home, tamaños, sugerencias de TalkBack, submenús, lectura al entrar (y no con TalkBack), Volver, hora visible, WhatsApp real y error, volumen 10 %, alto contraste, tutorial |

## 7. Casos de prueba manuales

**Prerequisito:** dispositivo Android real. Para la sección C, TalkBack activado.

### A. Navegación

| ID | Prioridad | Caso | Resultado esperado |
|---|---|---|---|
| A1 | P0 | Abrir la app | "¿Qué necesitas?" y 4 opciones numeradas de colores distintos. Sin barra superior ni "Volver". Botón de voz abajo |
| A2 | P0 | Tocar **1** | Vibra, abre "Asistencia" y la app lee *"Asistencia. 1, compartir pantalla..."* |
| A3 | P0 | Tocar **Volver** | Vuelve a la pantalla principal |
| A4 | P0 | Ruta guiada: "toca 1 y luego 3" | Se reproduce el tutorial, que explica el menú con números |
| A5 | P1 | Tocar una opción mientras la app lee el submenú | La lectura se corta y se ejecuta la opción |
| A6 | P1 | Botón Atrás de Android en un submenú | Vuelve a la pantalla principal |

### B. Acciones

| ID | Prioridad | Caso | Resultado esperado |
|---|---|---|---|
| B1 | P0 | 2 → 1 Qué hora es | La dice y la muestra en grande encima del botón de voz |
| B2 | P0 | 3 → 1 Abrir WhatsApp (instalado) | Dice "Abriendo WhatsApp" y **se abre WhatsApp** |
| B3 | P1 | 3 → 1 sin WhatsApp instalado | Diálogo accesible: *"WhatsApp no está instalado..."* |
| B4 | P0 | 4 → 4 Silencio | *"Voz al mínimo, 10 por ciento..."* y se sigue oyendo la app |
| B5 | P0 | 4 → 2 **Bajar** varias veces | Baja de 10 en 10 y se detiene en 10 %: *"La voz ya está al mínimo"* |
| B6 | P1 | 4 → 2 **Subir** | *"Volumen al X por ciento"*, también visible |
| B7 | P0 | 4 → 5 Alto contraste | Fondo negro, botones negros con borde blanco y texto amarillo; los números siguen visibles |
| B8 | P1 | Volver tras ver la hora | La respuesta en grande desaparece |

### C. TalkBack 🦻

| ID | Prioridad | Caso | Resultado esperado |
|---|---|---|---|
| C1 | P0 | Deslizar por la home | *"¿Qué necesitas?"*, *"Opción 1, Asistencia. Toca dos veces para ver: compartir pantalla, tutorial y leer mis fotos"*... en orden 1 a 4, después el botón de voz |
| C2 | P0 | Doble toque en Opción 2 | Abre Información; la app **no** lee el resumen (lo hace TalkBack) |
| C3 | P0 | En Configuración | *"Opción 1, Reiniciar datos móviles"*, *"Opción 2, Volumen de la voz"*, luego *"Bajar volumen"* y *"Subir volumen"* como botones separados |
| C4 | P1 | Botón Volver | *"Volver. Toca dos veces para volver al menú principal"* |

### D. Voz

| ID | Prioridad | Caso | Resultado esperado |
|---|---|---|---|
| D1 | P0 | Desde un submenú, mantener pulsado y decir "qué hora es" | Funciona igual que en la home |
| D2 | P1 | Decir "comandos de configuración" | *"Opción 4 del menú, Configuración. Puedes tocar el número o decirme: bajar volumen, subir volumen..."* |
| D3 | P1 | Decir "volumen al 5 por ciento" | Lo deja al 10 % y explica por qué |

### E. Abrir opciones por su número, con la voz (para quien no ve la pantalla)

Manteniendo pulsado el botón de voz. **Los números dependen de dónde estés:** en el menú principal, el primero es la
categoría; dentro de una categoría, el primero es una opción de esa categoría. Cada número siguiente baja un nivel
(categoría → opción → botón). Son los mismos números de la tabla de la sección 2.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| E1 | P0 | Categoría desde el menú principal | En la pantalla principal: "abre la opción 2" | Abre Información y lee *"Información. Hay 4 opciones..."* |
| E2 | P0 | Cadena desde el menú principal | En la principal: "abre la opción 2, 1" (también "opción dos uno", "opción 21") | Abre Información y **sin parar** dice la hora, sin leer antes la lista de opciones |
| E3 | P0 | Opción dentro de una categoría | Dentro de Información: "abre la opción 2" | Dice la fecha. **No** abre la categoría 2 |
| E4 | P0 | Botón de una fila con dos botones | Dentro de Configuración: "abre la opción 2" | *"Esa opción tiene 2 botones. Di "bajar volumen" o "subir volumen"."* Luego "opción 2, 1" baja el volumen y "opción 2, 2" lo sube |
| E5 | P0 | Cadena de tres niveles | En la principal: "abre la opción 4, 2, 1" | Abre Configuración y baja el volumen |
| E6 | P0 | Dentro de una categoría, sin decir la categoría | En Asistencia: "abre la opción 4, 1" | Lo toma como opción 4, botón 1 (no como categoría 4 + opción 1) |
| E7 | P1 | Número que no existe | En la principal: "abre la opción 9"; dentro de Información: "abre la opción 9" | *"El menú solo tiene 5 opciones."* / *"En Información solo hay 4 opciones."* |
| E8 | P1 | Con otra pantalla delante | En "Mis contactos", "Leer informe" o con un aviso abierto: "abre la opción 1" | *"Ahora no estás en un menú. Toca Volver para ir al menú principal."* No pulsa nada |
| E9 | P1 | Otras formas de decirlo | "abre la segunda opción", "pulsa la 2", "abre el 4 y luego el 1", "opción número tres" | Las entienden igual |
| E10 | P1 | Lo mismo que el botón | Comparar "abre la opción 4, 1" con pulsar 4 → 1 | Hace exactamente lo mismo (reiniciar datos móviles, con sus avisos) |
| E11 | P2 | Sin internet | Modo avión → "abre la opción 2, 1" | Funciona (la voz va con el reconocimiento del teléfono) |
| E12 | P2 | TalkBack | Con TalkBack activado | Abre la categoría sin que se solape con lo que lee TalkBack |

## 8. Siguiente paso previsto

Navegar por voz diciendo **"opción 1"**, **"opción 2"** (como en las centralitas). Encaja con esta estructura: `HomeMenu.categories[n - 1]`. Está registrado en el BACKLOG.
