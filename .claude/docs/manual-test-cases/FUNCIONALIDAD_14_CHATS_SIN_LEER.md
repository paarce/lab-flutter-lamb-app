# Funcionalidad 14: chats de WhatsApp sin leer: casos de prueba manuales

**ESTADO (14 dic 2026): verificado en el Samsung con una cuenta real** (WhatsApp 2.26.48.78, español, Android 16): abre
WhatsApp, pulsa "No leídos", lee el chat (nombre, hora, número), vuelve a elegir "Todos" y vuelve a lamb, y lo dice.
**Sin verificar:** varios chats a la vez, grupos con emojis, más de 5, el desplazamiento de la lista y otros idiomas.
Si algo falla, el diagnóstico (sección D) dice qué ve realmente.

Qué hace: abre WhatsApp, pulsa el filtro **No leídos**, lee de cada fila **solo el nombre, la hora y el número de
mensajes** (nunca el texto de los mensajes), quita el filtro, vuelve a lamb y dice los chats **de hoy** (máximo 5).
Funciona sin internet (solo lee la pantalla). Necesita el teléfono **desbloqueado** y el permiso de accesibilidad.

## A. Lectura (con una cuenta de WhatsApp con chats)

Preparación: que 2 o 3 chats (uno de ellos un grupo) tengan mensajes sin leer de hoy, y otro de ayer o antes.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Funciona | Menú 3 → 3 **Chats sin leer** | *"Voy a abrir WhatsApp para mirar los chats sin leer. No toques el teléfono: tardo unos segundos."*; se ve WhatsApp con el filtro **No leídos**; vuelve a lamb y dice *"Ya he terminado. Hoy tienes mensajes sin leer de 3 chats: María, Grupo Familia y Pedro."* (cuántos chats y sus nombres; **no** dice cuántos mensajes tiene cada uno) |
| A2 | P0 | Solo los de hoy | Con un chat sin leer de ayer | No se nombra; si solo hay de otros días: *"No tienes mensajes sin leer de hoy en WhatsApp. Tienes algunos de días anteriores."* |
| A3 | P0 | No lee mensajes | Escucha la frase | Dice nombres y números, **nunca** el contenido de ningún mensaje |
| A4 | P0 | Por voz | "chats sin leer", "dime los mensajes sin leer", "quién me ha escrito", "tengo mensajes" | Lo mismo que A1 |
| A5 | P1 | Ninguno | Sin mensajes sin leer | *"Ya he terminado. No tienes mensajes sin leer en WhatsApp."* (y vuelve a lamb) |
| A6 | P1 | Más de 5 | Con 7 chats sin leer de hoy | *"Hoy tienes mensajes sin leer de 7 chats. Los más recientes son: ..."* y nombra solo 5 |
| A7 | P1 | Grupos con emojis | Un grupo "Familia 👨‍👩‍👧 ❤️" | Dice "Familia", sin deletrear los emojis |
| A8 | P0 | Deja WhatsApp como estaba | Después de la lectura, abre WhatsApp | El filtro **Todos** vuelve a estar seleccionado (verificado). Son botones de opción: se vuelve a "Todos", no se "desmarca" No leídos |
| A9 | P0 | Sin internet | Modo avión → A1 | Funciona igual (lee lo que WhatsApp tenga en pantalla) |
| A10 | P1 | WhatsApp dentro de un chat | Deja WhatsApp abierto en una conversación → A1 | Sale a la lista y lee |
| A11 | P1 | Dos veces seguidas | Repite A1 al terminar | Mismo resultado; no se queda con el filtro puesto |
| A12 | P1 | Registro | Estado del teléfono → registro | `whatsAppUnread` con éxito; los fallos, con el motivo (`locked`, `filterNotFound`...) |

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
