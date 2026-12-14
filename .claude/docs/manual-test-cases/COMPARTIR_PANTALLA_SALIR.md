# Compartir pantalla: salir con "atrás" (caso de prueba manual)

**Bug (14 dic 2026):** con el código de sesión ya generado, al pulsar la flecha de volver (o el gesto de atrás) la
pantalla se cerraba pero **la sesión seguía abierta** y la pantalla se seguía compartiendo. Solo el botón
"Terminar Sesión" la cerraba.

**Arreglo:** atrás termina la sesión (con aviso de voz), y hay una red de seguridad si la pantalla desaparece por otro camino.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| S1 | P0 | Flecha de volver, sin nadie conectado | Asistencia → Compartir pantalla → (acepta el aviso del sistema) → con el código en pantalla, toca **Volver** (flecha de arriba) | Se oye *"Has dejado de compartir tu pantalla."*, se vuelve a la pantalla anterior y sale *"Sesión terminada"*. **La sesión queda cerrada**: un familiar que intente conectar con ese código no puede |
| S2 | P0 | Gesto o botón de atrás del sistema | Lo mismo con el gesto de atrás de Android | Igual que S1 |
| S3 | P0 | Con el familiar ya conectado | El familiar conecta; el usuario toca **Volver** | Pregunta *"¿Terminar sesión?"*. **Cancelar** sigue compartiendo; **Terminar** cierra la sesión |
| S4 | P0 | Comprobar que de verdad se cerró | Tras S1, mira Firestore → `remote_sessions` (sesión con ese código) | La sesión consta como terminada. En la cabecera del móvil ya no aparece el aviso de "compartiendo pantalla" |
| S5 | P1 | Terminar Sesión sigue igual | Botón **Terminar Sesión** del pie | Confirma, termina, vuelve a la pantalla principal y dice *"Has dejado de compartir tu pantalla."* |
| S6 | P1 | Desde la pantalla de espera inicial | Pulsar atrás mientras aún dice "Iniciando sesión remota" | Cancela y no queda sesión |
| S7 | P1 | Salir por otro camino | Con el código en pantalla, di "abre la opción..." / cualquier comando que cambie de pantalla | La sesión se cierra al salir (red de seguridad) |
| S8 | P2 | Ir a otra app sin salir de lamb | Con el código en pantalla, pulsa Inicio y abre otra app | La sesión **sigue** (así el familiar puede ayudar en otras apps); no se cierra al pasar a segundo plano |
