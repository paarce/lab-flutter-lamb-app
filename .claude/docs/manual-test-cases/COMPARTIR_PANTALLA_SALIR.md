# Compartir pantalla: salir con "atrás" (caso de prueba manual)

**Historia:** el 14 dic 2026 (#28) atrás terminaba la sesión, para que no quedara compartida sin que el
usuario lo supiera. El 28 dic 2026 eso se cambió: **impedía usar el resto de la aplicación mientras un familiar
ayuda** (Configuración, actualizar, otras funciones).

**Ahora:** atrás **solo sale de la pantalla** y la sesión sigue. Hay un **aviso en todos los menús** y la sesión se
termina con **Terminar Sesión**, desde el **visor web** o al reiniciarse la app.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| S1 | P0 | Atrás, sin nadie conectado | Asistencia → Compartir pantalla → (acepta el aviso del sistema) → con el código en pantalla, toca **Volver** | Se oye *"La sesión sigue abierta."* y se vuelve al menú. Arriba aparece el aviso naranja **"Compartir pantalla: esperando a tu familiar"** con el botón **Ver**. Un familiar puede conectar con ese código |
| S2 | P0 | Gesto o botón de atrás del sistema | Lo mismo con el gesto de atrás de Android | Igual que S1 |
| S3 | P0 | Atrás con el familiar conectado | El familiar conecta; el usuario toca **Volver** | **Sale sin preguntar** y la sesión sigue. El aviso dice **"Tu familiar puede ver tu pantalla"** |
| S4 | P0 | Volver a entrar | Con el aviso visible: toca **Ver** (o Asistencia → Compartir pantalla, o di "compartir pantalla") | Se ve la sesión tal cual: **el mismo código**, el mismo estado y **Terminar Sesión**. **No** pide permisos ni genera otro código |
| S5 | P0 | Usar otras funciones con la sesión abierta | Con la sesión abierta, ir a Configuración, Información, etc. | Todo funciona; el aviso naranja se ve en cada menú |
| S6 | P0 | Terminar desde la pantalla | Entra por **Ver** → **Terminar Sesión** → Terminar | Termina, vuelve a la principal, dice *"Has dejado de compartir tu pantalla."* y desaparece el aviso |
| S7 | P0 | Terminar desde el visor web | Con la sesión abierta y el usuario en un menú, el familiar pulsa desconectar en el visor | El aviso desaparece y se oye *"Sesión remota terminada"* |
| S8 | P0 | El familiar sale de Control Remoto desde el visor | En el visor, botón **Atrás** del teléfono | El teléfono vuelve al menú sin cerrar la sesión; el familiar sigue viendo y manejando |
| S9 | P1 | Comprobar en Firestore | Tras S6/S7, `remote_sessions` (sesión con ese código) | Consta como terminada. En la cabecera del móvil desaparece el aviso de "compartiendo pantalla" |
| S10 | P1 | Ir a otra app | Con la sesión abierta, pulsa Inicio y abre otra app | La sesión **sigue** |
| S11 | P1 | Actualizar con la sesión abierta | Configuración → Actualizar la app → Instalar | La app se reinicia al instalar y la sesión se corta (esperado); al abrir, no hay aviso de sesión |
| S12 | P1 | Atrás desde la espera inicial | Pulsar atrás mientras aún dice "Iniciando sesión remota" | Sale; la sesión que se estaba creando sigue su curso y se ve con el aviso |
