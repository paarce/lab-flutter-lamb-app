# Funcionalidad 15: buscar en YouTube por voz — casos de prueba manuales

**ESTADO: implementado SIN probar en un teléfono.** Lo primero que hay que comprobar es el caso A1: que el enlace
abre la **app** de YouTube y no el navegador (YouTube no documenta esto oficialmente).

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Abre la app de YouTube | Di "busca en YouTube recetas de arepas" | La voz dice *"Buscando en YouTube: recetas de arepas"*, se abre la **app** de YouTube con los resultados de esa búsqueda (no el navegador) |
| A2 | P0 | Por el botón | Asistencia (1) → "Buscar en YouTube" (4) | *"¿Qué quieres buscar en YouTube? Mantén pulsado el botón y dímelo."*; mantén el botón y di "gimnasia para mayores" → abre YouTube con esa búsqueda |
| A3 | P0 | Palabras de otros comandos | "busca en YouTube la hora del planeta"; "...recetas para cenar"; "...buenos días mi amor" | Busca exactamente eso; no dice la hora, no cancela, no lanza "ponme al día" |
| A4 | P1 | Variantes | "pon en YouTube música de Serrat", "quiero ver en YouTube partidos", "busca vídeos de cómo plantar tomates", "YouTube" | Todas buscan (la última pregunta qué buscar) |
| A5 | P1 | Tildes y símbolos | Busca "música de Simón Díaz" | Los resultados son los de esa búsqueda (tildes bien) |
| B1 | P0 | Sin internet | Modo avión → "busca en YouTube gatos" | *"Para buscar en YouTube necesitas internet."* No se abre nada |
| B2 | P1 | Cancelar la pregunta | Botón → tras la pregunta di "cancelar" (o "no", "nada") | *"De acuerdo, no busco nada."* |
| B3 | P1 | La pregunta caduca | Botón → espera más de un minuto → di "hola" | Saludo normal, no busca "hola" |
| B4 | P1 | Otro botón anula | Botón de YouTube → pulsa "Qué hora es" → di algo | No busca; es un comando normal |
| C1 | P1 | YouTube no instalado | (teléfono sin la app) | Se abre en el navegador con la búsqueda; si no puede, *"No he podido abrir YouTube. Pide ayuda a un familiar."* |
| C2 | P1 | Mala transcripción | Dilo en voz baja o con ruido | La voz repite lo que entendió; se ve en pantalla |
| D1 | P2 | Volver a lamb | Tras abrir YouTube, usar atrás / inicio | Se vuelve a lamb sin problemas |
| D2 | P1 | Registro | Estado del teléfono → Registro de comandos de voz | Aparece `searchOnApp` con éxito; sin internet, fallo con motivo `offline` |
| E1 | P2 | iPhone | Mismo comando en iPhone | Abre YouTube o el navegador con la búsqueda |
| F1 | P2 | TalkBack | Con TalkBack | "Opción 4, Buscar en YouTube" con su pista |
