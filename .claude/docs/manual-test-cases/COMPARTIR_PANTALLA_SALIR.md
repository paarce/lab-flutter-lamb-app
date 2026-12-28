# Compartir pantalla: salir con "atrás" (caso de prueba manual)

**Historia:** el 14 dic 2026 (#28) atrás terminaba la sesión, para que no quedara compartida sin que el
usuario lo supiera. El 28 dic 2026 eso se cambió: **impedía usar el resto de la aplicación mientras un familiar
ayuda** (Configuración, actualizar, otras funciones).

**Ahora:** atrás **solo sale de la pantalla** y la sesión sigue. Hay un **aviso en todos los menús** y la sesión se
termina con **Terminar Sesión**, desde el **visor web** o al reiniciarse la app.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| S1 | P0 | Atrás, sin nadie conectado | Asistencia → Compartir pantalla → (acepta el aviso del sistema) → con el código en pantalla, toca **Volver** | Se oye *"La sesión sigue abierta."* y se vuelve al menú. Arriba aparece el aviso **rojo de una línea "Compartiendo pantalla"** (todo el aviso se toca; sin botón aparte). Un familiar puede conectar con ese código |
| S2 | P0 | Gesto o botón de atrás del sistema | Lo mismo con el gesto de atrás de Android | Igual que S1 |
| S3 | P0 | Atrás con el familiar conectado | El familiar conecta; el usuario toca **Volver** | **Sale sin preguntar** y la sesión sigue. El aviso sigue diciendo **"Compartiendo pantalla"** |
| S4 | P0 | Volver a entrar | Con el aviso visible: toca el **aviso rojo** (o Asistencia → Compartir pantalla, o di "compartir pantalla") | Se ve la sesión tal cual: **el mismo código**, el mismo estado y **Terminar Sesión**. **No** pide permisos ni genera otro código |
| S5 | P0 | Usar otras funciones con la sesión abierta | Con la sesión abierta, ir a Configuración, Información, etc. | Todo funciona; el aviso rojo se ve en cada menú |
| S6 | P0 | Terminar desde la pantalla | Toca el aviso rojo → **Terminar Sesión** → Terminar | Termina, vuelve a la principal, dice *"Has dejado de compartir tu pantalla."* y desaparece el aviso |
| S7 | P0 | Terminar desde el visor web | Con la sesión abierta y el usuario en un menú, el familiar pulsa desconectar en el visor | El aviso desaparece y se oye *"Sesión remota terminada"* |
| S8 | P0 | El familiar sale de Control Remoto desde el visor | En el visor, botón **Atrás** del teléfono | El teléfono vuelve al menú sin cerrar la sesión; el familiar sigue viendo y manejando |
| S9 | P1 | Comprobar en Firestore | Tras S6/S7, `remote_sessions` (sesión con ese código) | Consta como terminada. En la cabecera del móvil desaparece el aviso de "compartiendo pantalla" |
| S10 | P1 | Ir a otra app | Con la sesión abierta, pulsa Inicio y abre otra app | La sesión **sigue** |
| S11 | P1 | Actualizar con la sesión abierta | Configuración → Actualizar la app → Instalar | La app se reinicia al instalar y la sesión se corta (esperado); al abrir, no hay aviso de sesión |
| S12 | P1 | Atrás desde la espera inicial | Pulsar atrás mientras aún dice "Iniciando sesión remota" | Sale; la sesión que se estaba creando sigue su curso y se ve con el aviso |
| S13 | P0 | Botón de voz en la pantalla | En Control Remoto, con el código dicho | Abajo hay el botón de voz azul; **Terminar Sesión** está dentro del contenido (ya no abajo) |
| S14 | P0 | Mandar el código por voz | Mantén pulsado y di **"manda el código a [contacto]"** | Dice *"Abriendo chat de [contacto]. El código ya está escrito: solo toca enviar."* Se abre su chat con *"Necesito ayuda con mi teléfono. Entra en https://lamb-dev-36c91.web.app y escribe este código: NNNNNN"* en la barra. **No se envía solo** |
| S15 | P0 | La sesión sigue al ir a WhatsApp | Tras S14, volver a lamb (Recientes) | La sesión sigue abierta (aviso rojo en los menús) |
| S16 | P1 | Abrir un chat sin código | Di **"abre el chat de [contacto]"** | Abre el chat con la barra vacía |
| S17 | P1 | Contacto con varios números o repetido | "manda el código a [contacto con 2 móviles]" | Se abre la lista para elegir (el mensaje no se conserva) |
| S18 | P1 | Terminar por voz | Di **"termina la sesión"** | Termina y dice *"Has dejado de compartir tu pantalla."*; desaparece el aviso |
| S19 | P1 | Sin sesión | Fuera de Compartir pantalla, di "manda el código a María" | *"Todavía no hay un código. Entra en Compartir pantalla primero."* |
| S20 | P1 | Repetir el código por voz | En Control Remoto, mantén pulsado y di **"repite el código"** | Dice *"Código de sesión: 2, 3, 8, 9, 6, 7"* (igual que el botón). Funciona también desde un menú con la sesión abierta |
