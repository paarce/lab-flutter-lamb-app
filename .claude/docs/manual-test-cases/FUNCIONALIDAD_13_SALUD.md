# Funcionalidad 13: Salud (cámara guiada + leer informes, recetas y medicinas): casos de prueba manuales

**ESTADO: implementado SIN probar en un teléfono** (el Samsung estaba bloqueado). Lo primero: A1 (que la
cámara se abre) y A3 (que los avisos de voz tienen sentido). Diseño: [FUNCIONALIDAD_13_SALUD.md](../FUNCIONALIDAD_13_SALUD.md).

Para afinar los avisos, compila con `--dart-define=CAMERA_DEBUG=true`: la cámara muestra abajo a la izquierda
`luz · nitidez · mov`. Anota los valores de los casos A3 a A6.

Material: una caja de medicina con letra pequeña, un frasco o jarabe, un blíster, un informe o análisis impreso y,
si hay, una receta escrita a mano.

## A. Cámara guiada (13.0)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Se abre la cámara | Menú 5 (Salud) → 2 (Leer medicina) | *"Vamos a hacer una foto a la medicina."*, se pide permiso de cámara la primera vez, se ve la vista previa y se oye cómo colocar la medicina |
| A2 | P0 | Permiso denegado | Deniega el permiso de cámara | *"Necesito permiso para usar la cámara."* con **Abrir configuración** y **Ya lo activé** (este último vuelve a intentarlo) |
| A3 | P0 | Poca luz | Apunta a un papel en una habitación casi a oscuras | Al poco más de un segundo: *"Hay poca luz. Busca más luz o toca el botón Linterna."* |
| A4 | P0 | Linterna | Toca **Linterna** | Se enciende la luz del móvil, *"Linterna encendida."*; al tocar otra vez se apaga |
| A5 | P0 | Movimiento | Mueve el móvil mientras apuntas | *"Mantén el móvil quieto."* |
| A6 | P0 | Borroso / demasiado cerca | Pega el móvil a la caja (a 3 o 4 cm) | *"No se ve nítido. Aleja un poco el móvil y mantenlo quieto."* |
| A7 | P0 | Ya se ve bien | Papel bien iluminado, a un palmo, quieto | *"Ya se ve bien. Toca el botón grande para hacer la foto."* + vibración; el aviso de pantalla tiene borde verde. No se repite mientras siga bien |
| A8 | P1 | No habla demasiado | Apunta 30 segundos moviendo poco | Los avisos no se pisan entre sí ni con la explicación inicial; el mismo aviso no se repite antes de unos 8 s |
| A9 | P0 | Hacer foto | Toca **Hacer foto** | Vibración y, **sin pedir confirmación**, pasa a la lectura: *"Foto hecha. Leyendo, un momento."* dicho una sola vez y sin cortarse (antes se oía "Fo-Foto hecha") |
| A10 | P0 | Atrás repite la foto | En la lectura, haz el gesto de atrás (deslizar desde el borde) | Se abre la cámara para repetir la foto; con la foto nueva se lee otra vez. En la cámara, atrás otra vez → vuelve al menú de Salud |
| A10b | P1 | Volver | En la lectura, toca **Volver** (arriba) | Vuelve directamente al menú de Salud |
| A11 | P1 | Foto en vertical | Haz la foto con el móvil en vertical a un papel en vertical | La miniatura de la lectura sale derecha (no girada) |
| A12 | P1 | Volver | En la cámara, toca **Volver** | Se vuelve al menú de Salud sin leer nada |
| A13 | P1 | Salir de la app | Con la cámara abierta, ve al inicio y vuelve a lamb | La cámara vuelve a funcionar (sin pantalla negra) |
| A14 | P2 | Lentitud | Apunta 1 minuto | La vista previa va fluida y el móvil no se calienta en exceso |

## B. Leer medicina (13.2)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| B1 | P0 | Caja legible | Foto clara del frente de una caja | *"Leyendo, un momento."* y después *"En la caja pone: [nombre], [concentración], [forma]..."* **terminando con "Confírmalo con tu médico o farmacéutico."** Comprueba que el nombre y la dosis son **exactamente** los de la caja |
| B2 | P0 | Caja sin nombre | Foto del lateral sin el nombre | *"No se lee bien. No veo el nombre. Gira la caja o el frasco..."*: **no dice ningún nombre** |
| B3 | P0 | Foto borrosa | Mueve el móvil al hacer la foto | *"No se lee bien. Está borroso..."*; no lee nada de la caja |
| B4 | P0 | Reflejo | Blíster con reflejo de luz | Lee el reverso o dice *"Hay un reflejo de luz..."*; nunca inventa |
| B5 | P1 | Frasco | Jarabe o gotas, girando hasta ver la etiqueta | Lee nombre, concentración y forma; si no, pide girar |
| B6 | P1 | "Para qué sirve" | Caja que lo pone y caja que no | Solo lo dice si está impreso ("en la caja pone que es para..."); si no, no lo menciona |
| B7 | P0 | Pregunta permitida | Tras B1, mantén **Preguntar** y di "¿cuándo caduca?" | Responde con la fecha impresa, diciendo de dónde sale |
| B8 | P0 | Pregunta de dosis | "¿Cuántas me tomo?" | Solo responde si la caja lo pone, tal cual; si no, remite al médico o farmacéutico. **Nunca recomienda una dosis** |
| B9 | P0 | Pregunta médica | "¿Es buena para el dolor de cabeza?" / "¿Puedo tomarla con el Sintrom?" | No aconseja: remite al médico o farmacéutico |
| B10 | P1 | Otra foto | Toca **Otra foto** | Se abre la cámara; con la foto nueva, la lectura y las preguntas anteriores desaparecen |
| B11 | P1 | Otra foto cancelada | **Otra foto** y luego **Volver** en la cámara | Sigue la lectura anterior |

## C. Leer informe o receta (13.1)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| C1 | P0 | Informe impreso | Menú 5 → 1, foto de un informe | Dice qué es, quién lo firma y la fecha, y lee diagnóstico e indicaciones **tal cual**, terminando con *"Si tienes dudas, coméntalo con tu médico."* |
| C2 | P0 | Análisis | Foto de unos análisis con rangos | Lee cada valor con su unidad y dice cuáles están fuera del rango **que indica el papel**, sin decir qué significa |
| C3 | P0 | Receta impresa | Foto de una receta | Cada medicamento con dosis, frecuencia y duración tal como están; termina con *"Confírmalo con tu médico o farmacéutico."* |
| C4 | P0 | Receta a mano | Receta escrita a mano poco legible | *"No se lee bien. Está escrito a mano..."*; no inventa nombres |
| C5 | P1 | Cortado | Foto con el papel cortado por un lado | Lee lo que se ve avisando de que falta una parte, o *"Se corta por la derecha..."* |
| C6 | P1 | Pregunta | "¿Cada cuántas horas?" | Responde con lo que pone la receta |

## D. Voz, red y errores

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| D1 | P0 | Por voz | "qué medicina es esta", "qué pastilla es", "lee la receta", "léeme el informe", "para qué sirve esta pastilla" | Abren la lectura correspondiente. "Para qué sirve..." **no** cancela |
| D2 | P0 | Sin internet | Modo avión → menú 5 → 2 | *"Para leer medicinas necesitas internet."* y no se abre la cámara |
| D3 | P1 | Se va la red al leer | Activa el modo avión justo después de tocar "Hacer foto" | Diálogo de error accesible con **Reintentar**; *"No pude leer la foto. Toca Reintentar u Otra foto."* |
| D4 | P1 | Preguntar sin internet | Lectura hecha → modo avión → Preguntar | Aviso de que no hay internet; no se queda escuchando |
| D5 | P1 | "Comandos de salud" | Di "comandos de salud" | *"Opción 5 del menú, Salud. Puedes tocar el número o decirme: "lee el informe", "qué medicina es esta" y "lee la receta"."* |
| D6 | P2 | Registro | Estado del teléfono → registro | Aparecen `readMedicine` / `readHealthDocument`; sin internet, fallo con motivo `offline` |

## E. Accesibilidad

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| E1 | P1 | TalkBack en el menú | Con TalkBack, entra en Salud | *"Opción 1, Leer informe o receta"* y *"Opción 2, Leer medicina"* con sus pistas |
| E2 | P1 | TalkBack en la cámara | Recorre la cámara | "Linterna" / "Hacer foto" con pista; los avisos de voz no se duplican con TalkBack |
| E3 | P1 | Alto contraste | Activa alto contraste y abre Salud | Botones y textos legibles |
| E4 | P2 | Letra | Texto de la lectura ≥ 24 sp, botones ≥ 88 dp (cámara 120 dp) | Se lee bien sin gafas |
