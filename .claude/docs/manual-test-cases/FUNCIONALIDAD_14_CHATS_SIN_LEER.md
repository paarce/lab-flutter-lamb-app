# Funcionalidad 14: chats de WhatsApp sin leer: casos de prueba manuales

**ESTADO (14 dic 2026): verificado en el Samsung con una cuenta real** (WhatsApp 2.26.48.78, español, Android 16): abre
WhatsApp, pulsa "No leídos", lee el chat (nombre, hora, número), vuelve a elegir "Todos" y vuelve a lamb, y lo dice.
**Sin verificar:** varios chats a la vez, grupos con emojis, más de 5, el desplazamiento de la lista y otros idiomas.
Si algo falla, el diagnóstico (sección D) dice qué ve realmente.

Qué hace: abre WhatsApp, pulsa el filtro **No leídos**, lee de cada fila **solo el nombre, la hora y el número de
mensajes** (nunca el texto de los mensajes), quita el filtro, vuelve a lamb y dice **todos los chats sin leer, separados por día: de hoy, de ayer y de días anteriores** (cuántos y los 5 primeros nombres).
Funciona sin internet (solo lee la pantalla). Necesita el teléfono **desbloqueado** y el permiso de accesibilidad.

## A. Lectura (con una cuenta de WhatsApp con chats)

Preparación: que 2 o 3 chats (uno de ellos un grupo) tengan mensajes sin leer, de **días distintos**: hoy, ayer y antes de ayer.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Funciona | Menú 3 → 3 **Chats sin leer** | *"Voy a abrir WhatsApp para mirar los chats sin leer. No toques el teléfono: tardo unos segundos."*; se ve WhatsApp con el filtro **No leídos**; vuelve a lamb y dice *"Ya he terminado. Tienes mensajes sin leer de 3 chats. De hoy: María y Grupo Familia. De ayer: Pedro."* (cuántos chats, sus nombres y **de qué día**; **no** dice cuántos mensajes tiene cada uno) |
| A2 | P0 | Por día | Con chats sin leer de hoy, de ayer y de antes de ayer | Tres bloques, en ese orden, sin nombrar los días vacíos: *"Tienes mensajes sin leer de 4 chats. De hoy: Ana y Beto. De ayer: Carla. De días anteriores: Dani."* Si solo hay de ayer, también los nombra: *"...de 2 chats. De ayer: Carla y Pedro."* (antes decía *"No tienes mensajes sin leer de hoy"*) |
| A3 | P0 | No lee mensajes | Escucha la frase | Dice nombres y números, **nunca** el contenido de ningún mensaje |
| A4 | P0 | Por voz | "chats sin leer", "revisa mis WhatsApps sin leer", "revisa mis whatsapps", "dime los mensajes sin leer", "quién me ha escrito", "tengo mensajes" | Lo mismo que A1 |
| A5 | P1 | Ninguno | Sin mensajes sin leer | *"Ya he terminado. No tienes mensajes sin leer en WhatsApp."* (y vuelve a lamb) |
| A6 | P1 | Más de 5 | Con 7 chats sin leer | *"Tienes mensajes sin leer de 7 chats. De hoy: ... De ayer: ... Y de 2 chats más."* Nombra solo 5 (hoy primero) |
| A7 | P1 | Grupos con emojis | Un grupo "Familia 👨‍👩‍👧 ❤️" | Dice "Familia", sin deletrear los emojis |
| A8 | P0 | Deja WhatsApp como estaba | Después de la lectura, abre WhatsApp | El filtro **Todos** vuelve a estar seleccionado (verificado). Son botones de opción: se vuelve a "Todos", no se "desmarca" No leídos |
| A9 | P0 | Sin internet | Modo avión → A1 | Funciona igual (lee lo que WhatsApp tenga en pantalla) |
| A10 | P1 | WhatsApp dentro de un chat | Deja WhatsApp abierto en una conversación → A1 | Sale a la lista y lee |
| A11 | P1 | Dos veces seguidas | Repite A1 al terminar | Mismo resultado; no se queda con el filtro puesto |
| A12 | P1 | Registro | Estado del teléfono → registro | `whatsAppUnread` con éxito; los fallos, con el motivo (`locked`, `filterNotFound`...) |

## A2. Garantía: WhatsApp SIEMPRE queda en el filtro "Todos"

**Regla de producto (15 dic 2026):** pase lo que pase (éxito, error, tiempo agotado, el usuario se va a otra app), WhatsApp debe
quedar mostrando **todos los chats**. Quien no ve la pantalla no puede arreglar un filtro olvidado.

**Auditoría del código (15 dic 2026): caminos que podían dejar otro filtro** y cómo se cierran:

| # | Camino | Antes | Ahora |
|---|---|---|---|
| 1 | Tiempo máximo (45 s) | Cerraba sin restaurar | Pasa por la fase de restauración |
| 2 | Error interno inesperado | Cerraba sin restaurar | Ídem |
| 3 | WhatsApp deja de estar delante (otra app, llamada) | Cerraba sin restaurar | **Vuelve a abrir WhatsApp** y restaura |
| 4 | El desplazamiento de la lista esconde la fila de filtros | No encontraba "Todos" | **Sube la lista** hasta verlos |
| 5 | Restaurar sin comprobar | Un intento, sin verificar | **Verifica** que "Todos" quedó seleccionado y reintenta (hasta 30 intentos) |
| 6 | "El filtro ya estaba puesto" | Se saltaba la restauración | Se restaura siempre |
| 7 | La app o el servicio mueren a mitad | Sin constancia | **Marca persistente** (`filter_dirty`), anotada *antes* de tocar el filtro y borrada solo al verificar "Todos" |
| 8 | WhatsApp en otra pestaña o dentro de un chat | No encontraba los filtros | Va a la pestaña **Chats** (y atrás si está en un chat) |

Si aun así no se pudiera comprobar, lamb **lo dice**: *"Atención: no he podido dejar WhatsApp mostrando todos los chats. Di 'abre WhatsApp todos' para arreglarlo."*

**Arreglo manual:** **"abre WhatsApp todos"** (también "whatsapp todos los chats", "quita el filtro de whatsapp", "arregla whatsapp") o el botón
**3 → 4 "WhatsApp con todos los chats"**. Abre WhatsApp, deja "Todos" comprobado y **se queda en WhatsApp**. Además, **"Abrir WhatsApp"** (3 → 1) lo arregla solo si
quedó marcado un filtro de una vez anterior.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| G1 | P0 | Uso normal | "chats sin leer"; luego abre WhatsApp | Filtro **Todos** seleccionado (verificado) |
| G2 | P0 | Interrumpido | Tras elegir "No leídos", pulsa Inicio | lamb vuelve a abrir WhatsApp y deja "Todos" (verificado) |
| G3 | P0 | Peor estado a mano | En WhatsApp elige "No leídos" y ve a la pestaña Novedades; en lamb 3 → 4 | Va a Chats, elige Todos, lo comprueba y se queda en WhatsApp (verificado) |
| G4 | P0 | Por voz | Con un filtro puesto: "abre WhatsApp todos" | *"Voy a abrir WhatsApp con todos los chats."* … *"Listo. WhatsApp está abierto con todos los chats."* |
| G5 | P1 | Lista desplazada | Con muchos chats sin leer (más de ~7) | Sube la lista y deja Todos **(sin verificar: faltan chats para provocarlo)** |
| G6 | P1 | Dentro de un chat | Deja WhatsApp dentro de un chat y pide "chats sin leer" | Sale del chat y deja Todos. **Ojo:** al abrir un chat sin leer se marca como leído |
| G7 | P1 | Marca persistente | Interrumpe lamb a mitad (cerrarla desde recientes) y pide "abrir WhatsApp" | Lo arregla al abrir **(sin verificar)** |
| G8 | P1 | Sin poder restaurar | Si pasa | Lo dice y manda a "abre WhatsApp todos" |

## B. Errores (se pueden probar sin cuenta)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| B1 | P0 | WhatsApp sin configurar | En este Samsung (WhatsApp instalado sin número) → 3 → 3 | Abre WhatsApp, ve la pantalla de registro, vuelve a lamb y dice *"WhatsApp todavía no está configurado en este teléfono. Pide ayuda a un familiar."* No toca nada de WhatsApp |
| B2 | P0 | Teléfono bloqueado | Pide por voz con la pantalla bloqueada | *"El teléfono está bloqueado. Desbloquéalo y vuelve a pedírmelo."* No abre nada |
| B3 | P0 | Sin accesibilidad | Desactiva el servicio de accesibilidad → 3 → 3 | *"Para hacer esto necesito el permiso de accesibilidad. Pide a un familiar que lo active en Estado del teléfono."* |
| B4 | P1 | Sin WhatsApp | (teléfono sin WhatsApp) | *"No encuentro WhatsApp en este teléfono."* |
| B5 | P1 | WhatsApp en otro idioma | Cambia WhatsApp/teléfono a inglés | Funciona (reconoce *Unread*) o dice *"No he podido mirar los chats sin leer..."*; nunca inventa chats |
| B6 | P1 | Voz | El aviso de antes no se corta | Se oye entero antes del resultado |

## C. Accesibilidad

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| C1 | P1 | TalkBack | Con TalkBack, menú 3 | *"Opción 3, Chats sin leer"* con su pista (abrirá WhatsApp unos segundos) |
| C2 | P1 | Menú | WhatsApp: 1 Abrir WhatsApp, 2 Mis contactos, 3 Chats sin leer | Los números 1 y 2 no han cambiado |

## D. Diagnóstico (si A1 falla o el resultado no es el esperado)

La app deja en logcat la **estructura de la pantalla de WhatsApp con los textos tapados** (letras → `a`, cifras → `9`;
solo se ven tal cual las etiquetas de la propia interfaz como "No leídos" o "Ayer"). Nunca salen nombres ni mensajes.

```bash
adb logcat -c
# pide "chats sin leer" en el teléfono
adb logcat -d -s WhatsAppUnread
```

Con eso se ven los ids, las clases y las posiciones de las filas, y se ajusta la lectura. Pásame ese volcado.
