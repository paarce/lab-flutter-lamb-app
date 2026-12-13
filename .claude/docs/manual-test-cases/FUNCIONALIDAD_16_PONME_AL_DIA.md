# Funcionalidad 16: "Ponme al día" (versión 1) — casos de prueba manuales

Qué hace: saluda según la hora, dice la hora y la fecha y deja la pregunta abierta. Sin internet funciona igual.
El paso de WhatsApp (chats sin leer) llega con la funcionalidad 14.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Por botón | Asistencia (1) → "Ponme al día" (1) | La voz dice *"Buenos días. Son las ... Hoy es ..."* y *"¿Qué quieres hacer? Mantén pulsado el botón para decírmelo."*; ambos datos se ven en pantalla |
| A2 | P0 | Por voz: "ponme al día" | Mantén el botón y di "ponme al día" | Igual que A1 |
| A3 | P0 | Por voz: "buenos días" | Di "buenos días" | Lanza la rutina (ya **no** responde "no puedo mantener conversaciones") |
| A4 | P1 | Otras formas | "buen día", "empezar el día", "resumen del día", "qué hay de nuevo", "ponme al día ahora" | Todas lanzan la rutina; "ponme al día ahora" **no** dice solo la hora |
| B1 | P0 | Saludo según la hora | Probar por la mañana, por la tarde (12-20 h) y por la noche | "Buenos días" / "Buenas tardes" / "Buenas noches" |
| B2 | P1 | Dato a dato | Comparar con "qué hora es" y "qué día es hoy" | Mismos datos |
| C1 | P0 | Decir "hola" | Di "hola" | Saludo amable que enseña: *"Si quieres que te ponga al día, di: ponme al día."* No lanza la rutina |
| C2 | P1 | "Buenas tardes" / "buenas noches" | Dilo | Igual que "hola" |
| D1 | P0 | Otro comando después | Tras la rutina, mantén el botón y di "qué hora es" | Funciona con normalidad (no escucha sola) |
| D2 | P1 | Cortar la rutina | Pulsa el botón de voz mientras habla | Se corta la voz |
| E1 | P0 | Sin internet | Modo avión → "ponme al día" | Funciona igual |
| E2 | P1 | Numeración | Asistencia | 1 Ponme al día, 2 Compartir pantalla, 3 Tutorial, 4 Leer mis fotos; el tutorial dice "para leer tus fotos, toca 1 y luego 4" |
| F1 | P2 | TalkBack | Con TalkBack activo | "Opción 1, Ponme al día", con su pista; la voz de la app no se pisa con TalkBack |
| G1 | P1 | Registro | Estado del teléfono → Registro de comandos de voz | La petición aparece como éxito con el comando `startTheDay` |
