# Funcionalidad 13: Salud (cámara guiada + leer informes, recetas y medicinas): casos de prueba manuales

**ESTADO: implementado SIN probar en un teléfono** (el Samsung estaba bloqueado). Lo primero: A1 (que la
cámara se abre), A3 a A8d (que los avisos de voz tienen sentido) y F1 (lectura sin internet con su aviso). Diseño: [FUNCIONALIDAD_13_SALUD.md](../FUNCIONALIDAD_13_SALUD.md).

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
| A8b | P0 | Sin letras | Apunta a una pared o mesa lisa con buena luz | *"No se ve nítido..."* o *"No veo letras. Apunta a la parte escrita."*; nunca *"ya se ve bien"* |
| A8c | P0 | Se corta | Apunta a una caja dejando el nombre cortado por la derecha | *"Se corta por la derecha. Mueve el móvil un poco a la derecha."* (prueba también izquierda, arriba y abajo, con el móvil en vertical) |
| A8d | P1 | Muy cerca / lejos | Acerca mucho el papel (se corta por los dos lados) y luego aléjalo a un metro | *"Está muy cerca y se corta..."* / *"Las letras se ven pequeñas. Acerca un poco el móvil."* |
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
| D2 | P0 | Sin internet abre la cámara | Modo avión → menú 5 → 2 | *"Vamos a hacer una foto a la medicina."* y la cámara funciona con sus avisos |
| D3 | P1 | Se va la red al leer | Activa el modo avión justo después de tocar "Hacer foto" | Sin diálogo de error: pasa a la lectura sin internet (sección F) |
| D4 | P1 | Preguntar sin internet | Lectura con IA hecha → modo avión → Preguntar | Aviso de que no hay internet; no se queda escuchando |
| D5 | P1 | "Comandos de salud" | Di "comandos de salud" | *"Opción 5 del menú, Salud. Puedes tocar el número o decirme: "lee el informe", "qué medicina es esta" y "lee la receta"."* |
| D6 | P2 | Registro | Estado del teléfono → registro | Aparecen `readMedicine` / `readHealthDocument`; sin internet, fallo con motivo `offline` |

## F. Sin internet (13.5)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| F1 | P0 | Aviso antes de leer | Modo avión → 5 → 2 → foto clara de una caja → Usar foto | **Antes de leer nada:** *"No tengo internet. Voy a leerte solo el texto que reconozco en la foto. Puede que no sea fiable y que falten o sobren palabras. Confírmalo con tu médico o farmacéutico."* Después el texto de la caja y *"Esta lectura puede tener errores. Cuando haya internet, toca Leer con internet."* |
| F2 | P0 | Cada vez | Repite F1 con otra foto, y toca **Repetir** | El aviso se dice **cada vez**, también al repetir |
| F3 | P0 | Tal cual | Compara lo leído con la caja | Lee lo impreso, sin completar ni corregir. "500 mg" se dice "500 miligramos" |
| F4 | P1 | Palabra dudosa | Caja con brillo o letra pequeña | Las palabras dudosas aparecen como *"(dudosa: ...)"* y se dicen así |
| F5 | P0 | Sin texto | Foto de una superficie sin letras | *"No tengo internet y no he podido leer el texto de esta foto. Cuando vuelva la conexión, toca Leer con internet y te la leo."* Sin pedir repetir la foto |
| F5b | P0 | El reconocimiento funciona | Foto clara de una caja, sin internet | Lee el texto de la caja (si dice F5 con una caja clara, mira `adb logcat \| grep mlkit`: el reconocimiento está fallando) |
| F6 | P0 | Sin preguntas | Tras F1 | No aparece **Preguntar** |
| F7 | P0 | Vuelve internet | Tras F1, quita el modo avión | En unos segundos: *"Ya hay internet. Toca Leer con internet para una lectura más fiable."* y aparece el botón **Leer con internet**; al tocarlo, lectura completa con la IA y ya se puede preguntar |
| F8 | P1 | Receta a mano | Modo avión → 5 → 1 → receta manuscrita | Aviso, y lo poco que reconozca (o "no reconozco ningún texto"); nunca inventa |
| F9 | P1 | Informe impreso | Modo avión → 5 → 1 → informe | Aviso y el texto del informe línea a línea |

## G. Guardar y "Mis fotos de salud" (13.3)

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| G1 | P0 | Primera vez | Tras leer una medicina, toca **Guardar** | Voz y diálogo: *"La foto se guardará en la galería del teléfono, en un álbum de Lamb. Si tienes copia de las fotos en la nube... ¿La guardo?"* con **Guardar** / **No guardar** |
| G2 | P0 | Guardar | Toca **Guardar** en el diálogo | *"Foto guardada en el álbum Lamb Medicinas. Para verla, ve a Mis fotos de salud."*; el botón pasa a **Guardada**. En la galería del teléfono aparece el álbum **Lamb Medicinas** con la foto (derecha, no girada) |
| G3 | P0 | Ya no pregunta | Lee otra foto y toca **Guardar** | Se guarda sin diálogo |
| G4 | P1 | No guardar | Desinstala/borra datos o usa otro teléfono → G1 → **No guardar** | *"De acuerdo, no la guardo."* y no aparece nada en la galería |
| G5 | P1 | Álbum según lo leído | Guarda un informe (5 → 1) y una receta | Van a **Lamb Informes** y **Lamb Recetas** |
| G6 | P1 | Sin internet | Modo avión → lee una medicina → **Guardar** | Se guarda en **Lamb Medicinas** |
| G7 | P0 | Mis fotos de salud | Menú 5 → 3 (o "mis medicinas") | *"Abriendo tus fotos de salud..."*; título **Mis fotos de salud**; solo las fotos guardadas, la más reciente primero; al quedarse en una la lee terminando con *"Confírmalo con tu médico o farmacéutico."* |
| G8 | P1 | Sin fotos guardadas | En un teléfono sin fotos de salud, 5 → 3 | *"Todavía no has guardado fotos de salud..."* |
| G9 | P1 | No mezcla | Ten otras fotos en la galería | En "Mis fotos de salud" no aparecen; en "Leer mis fotos" (1 → 4) sí aparecen todas |
| G10 | P2 | iPhone | G1 a G7 en iPhone | Álbum "Lamb Medicinas" en Fotos |

## E. Accesibilidad

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| E1 | P1 | TalkBack en el menú | Con TalkBack, entra en Salud | *"Opción 1, Leer informe o receta"* y *"Opción 2, Leer medicina"* con sus pistas |
| E2 | P1 | TalkBack en la cámara | Recorre la cámara | "Linterna" / "Hacer foto" con pista; los avisos de voz no se duplican con TalkBack |
| E3 | P1 | Alto contraste | Activa alto contraste y abre Salud | Botones y textos legibles |
| E4 | P2 | Letra | Texto de la lectura ≥ 24 sp, botones ≥ 88 dp (cámara 120 dp) | Se lee bien sin gafas |
