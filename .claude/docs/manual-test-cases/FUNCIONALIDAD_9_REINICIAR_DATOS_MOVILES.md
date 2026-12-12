# Funcionalidad 9: reiniciar datos móviles — casos de prueba manuales

**ESTADO: verificado en un Samsung (One UI, Android 16, español, con SIM) el 12 dic 2026.**
Camino feliz por botón: los datos pasaron de encendidos → apagados (~3 s) → encendidos, el panel
se cerró y la app dijo "Ya tienes internet." Resultado del servicio: `ok`.
Sin probar todavía: por voz, casos de error (B–E), TalkBack, otras marcas e idiomas.

**Hallazgos de la prueba real**
- One UI **no atiende `ACTION_CLICK`** en el icono "Datos móviles" del panel rápido (devuelve `false`
  aunque el icono es `clickable` y `enabled`). Se resuelve con un **toque por coordenadas**
  (gesto de accesibilidad) en el centro del icono; el servicio ya tenía `canPerformGestures`.
- El icono se encuentra por su `contentDescription` "Datos móviles" y está en la 1.ª página.
- **Sin SIM** (`gsm.sim.state=ABSENT`) el flujo no puede completarse: no hay datos móviles reales.
  Probar siempre con SIM.
- No forzar el cierre de la app con `adb shell am force-stop` antes de probar: **desactiva el
  servicio de accesibilidad** y el comando responde "necesito el permiso de accesibilidad".

Qué hace: el comando "resetea los datos móviles" (o el botón 4 · 1 "Reiniciar datos móviles")
avisa por voz, apaga y vuelve a encender los datos móviles pulsando el icono del panel rápido
con el servicio de accesibilidad, y avisa al terminar. Funciona sin internet (lo entiende el
parser local).

**Preparación**: Samsung con la accesibilidad de lamb **activada** (Estado del teléfono en verde),
teléfono **desbloqueado**, con SIM y datos móviles activados. Wi-Fi apagado para ver el efecto.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Camino feliz por voz | Mantén el botón de voz y di "resetea los datos móviles" | La voz dice "Voy a reiniciar los datos móviles. No toques ni apagues el teléfono: tarda unos segundos." Después se abre el panel rápido, el icono de datos móviles se apaga y ~3 s después se enciende, el panel se cierra y la voz dice "Listo. Los datos móviles se reiniciaron con éxito." |
| A2 | P0 | Camino feliz por botón | Configuración (4) → "Reiniciar datos móviles" (1) | Igual que A1 |
| A3 | P0 | Aviso de que vuelve internet | Tras A1, espera hasta ~16 s | "Ya tienes internet." (o "Todavía no hay señal. Puede tardar un poco más." si no hay cobertura). El botón de voz deja de estar naranja si volvió |
| A4 | P1 | Sin internet, por voz | Modo avión OFF, Wi-Fi OFF y datos sin señal (o con el botón naranja) → di "reinicia los datos" | El comando se entiende con la voz del teléfono; mismo flujo |
| B1 | P0 | El icono de datos móviles no está en la 1.ª página | Quita el icono de la primera página del panel (edítalo) | A los ~2,5 s la app desliza el panel a la siguiente página y lo encuentra |
| B2 | P0 | Datos estaban apagados | Apaga los datos móviles a mano y repite A1 | "Los datos móviles estaban apagados. Ya los he encendido." (un solo toque; los deja encendidos) |
| B3 | P1 | Reintento del toque | (difícil de forzar) | Si el primer toque no cambia el estado, vuelve a pulsar una vez |
| C1 | P0 | Sin servicio de accesibilidad | Desactívalo en Ajustes → di el comando | "Para hacer esto necesito el permiso de accesibilidad. Pide a un familiar que lo active en Estado del teléfono." No se abre ningún panel |
| C2 | P1 | Icono no encontrado | Quita el icono de datos móviles del panel por completo | Tras ~8 s: "No he podido reiniciar los datos móviles. Pide ayuda a un familiar." El panel se cierra y los datos siguen como estaban |
| C3 | P0 | Los datos NO quedan apagados | Repite A1 5 veces | Los datos móviles quedan siempre encendidos al terminar (si no, debe decir "se han quedado apagados") |
| C4 | P1 | Pantalla bloqueada | Bloquea el teléfono y lanza el comando (con otra vía) | No hace nada raro; fallo con aviso de ayuda |
| C5 | P1 | Doble comando | Di el comando dos veces seguidas muy rápido | La segunda dice "Ya lo estoy haciendo. Espera un momento." o el botón está ocupado |
| C6 | P2 | Usuario toca durante el reinicio | Toca la pantalla mientras está el panel abierto | Puede fallar; debe terminar con aviso (no quedarse colgado más de 40 s) |
| D1 | P1 | TalkBack | Con TalkBack activo | El botón se lee "Reiniciar datos móviles" con su pista; el panel abierto por el servicio no rompe TalkBack |
| D2 | P2 | iPhone | Di el comando en el iPhone | "Esto solo funciona en teléfonos Android." |
| E1 | P1 | Otro idioma del teléfono | Pon el teléfono en inglés | Encuentra "Mobile data". Otros idiomas: no soportados (lista en `MobileDataResetter.kt`) |
| E2 | P2 | Otras marcas | Xiaomi/Motorola/Pixel | Probable que el icono se llame distinto: anotar el texto real y añadirlo |

## Qué mirar si falla
- `adb logcat -s MobileDataResetter` dice en qué paso se detuvo (tile found, clicking, Finished: <código>).
- Códigos: `ok`, `was_off`, `tile_not_found`, `toggle_failed`, `left_off`, `unreadable`, `timeout`, `panel_failed`.
- Si Samsung muestra la 1.ª vez un panel reducido (solo una fila), puede hacer falta pasar a la vista expandida.

## Límites conocidos
- Android no permite tocar los datos móviles directamente: se simula el toque del usuario en el panel rápido.
- Con Wi-Fi conectado, reiniciar los datos móviles no cambia nada visible.
- Solo reconoce el icono por su texto ("Datos móviles", "Mobile data", ...).
