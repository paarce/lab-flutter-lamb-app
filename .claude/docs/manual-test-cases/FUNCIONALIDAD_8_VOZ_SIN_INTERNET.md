# Funcionalidad 8: voz sin internet — casos de prueba manuales

Qué hace: el botón de voz detecta si hay internet de verdad. Sin internet se pone **naranja**,
avisa por voz la primera vez y, si el teléfono lo permite, entiende frases sencillas con el
reconocimiento del propio teléfono. Si conectar tarda, la voz dice "Un momento, estoy conectando".

**Preparación**: Samsung (Android) con el paquete de voz en español sin conexión descargado
(Ajustes → Administración general → Idioma → Servicios de voz → Reconocimiento de voz de Google →
Reconocimiento sin conexión → Español). Probar también **sin** ese paquete (caso B7).
Datos móviles y wifi se apagan con el modo avión.

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Con internet, todo normal | Mantén el botón y di "qué hora es" | Gris "Conectando..." un instante, luego rojo "Suelta para terminar"; vibra fuerte al empezar a oír; responde la hora. El botón NO es naranja |
| A2 | P1 | Internet lento | Limita la red (wifi lejos del router, o datos 2G) y mantén el botón | Si tarda más de ~1,5 s la voz dice "Un momento, estoy conectando." Al conectar se calla y vibra |
| A3 | P1 | Soltar mientras conecta | Con internet lento, suelta antes de que conecte | Vuelve a reposo sin decir ningún error |
| B1 | P0 | Modo avión → botón naranja | Activa el modo avión y espera ≤ 20 s | Botón **naranja**, icono wifi tachado, "Sin internet. Mantén presionado para hablar" y texto "Sin internet: solo entiendo frases sencillas" |
| B2 | P0 | Primer intento sin internet | Mantén el botón | No escucha: la voz dice "No hay internet. Aun así puedes hablarme con frases sencillas... También puedes usar los botones con números." |
| B3 | P0 | Segundo intento: voz del teléfono | Mantén el botón y di "qué hora es" | Rojo "Te escucho" → responde la hora (sin internet) |
| B4 | P1 | Comando de contactos sin internet | "chat de María" | Se abre la búsqueda en la agenda (o la lista) si hay contacto; no se queda colgado |
| B5 | P1 | Frase que solo la IA entendería | Di una frase larga y rara | Responde "no entendí" (sin esperar 3 s a la IA) |
| B6 | P0 | Vuelve internet | Desactiva el modo avión | En ≤ 20 s el botón vuelve a su color normal. Si vuelves a quedarte sin internet, el aviso hablado se repite |
| B7 | P1 | Sin paquete de voz offline | Quita el paquete de español sin conexión; modo avión; mantén el botón dos veces | 1.ª: "No hay internet y ahora no puedo escucharte. Usa los botones con números." (o aviso con frases si Android no detecta el fallo). 2.ª: "Sin internet. Usa los botones con números." o "No puedo entenderte sin internet..." |
| B8 | P0 | Los botones numerados funcionan | Modo avión → pulsa botones del menú | Hora, batería, volumen, etc. funcionan igual |
| C1 | P1 | Wifi conectado pero sin salida | Conecta a un wifi sin internet (hotspot sin datos) | En ≤ 20 s el botón se pone naranja aunque el wifi aparezca conectado |
| C2 | P1 | Se corta a mitad de frase | Mantén el botón con internet y activa modo avión hablando | Al soltar: sin texto raro; el siguiente intento ya muestra el naranja |
| C3 | P2 | TalkBack | Con TalkBack, botón naranja | Lee "Sin internet. Mantén presionado para hablar" + pista de que entiende menos palabras |
| E1 | P0 | "Leer mis fotos": preguntar sin internet | Entra en una foto ya leída, activa el modo avión y mantén "Preguntar" | No se queda grabando: aparece el diálogo con voz "No tienes conexión a internet. Verifica WiFi o datos móviles." y solo "Cerrar". El botón de voz del menú está naranja |
| E2 | P1 | Preguntar y se pierde la conexión al conectar | Con internet muy lento/cortado, mantén "Preguntar" | Mismo diálogo; al soltar no pasa nada más |
| E3 | P1 | Leer fotos nuevas sin internet | Modo avión → cambia a una foto sin leer | Diálogo de sin conexión con "Reintentar" (comportamiento ya existente, caso D1 de la 6.4) |
| D1 | P2 | iPhone | Modo avión → botón de voz | Naranja y aviso; voz del teléfono solo si el idioma español está disponible en el dictado del iPhone |

## Límites conocidos
- La precisión sin internet es menor; sirve para comandos cortos.
- "Leer mis fotos": las **preguntas** sobre una foto necesitan internet (la voz y la IA): sin él se avisa enseguida, sin intentar grabar.
- El control remoto y la IA de apoyo del parser no funcionan sin internet.
