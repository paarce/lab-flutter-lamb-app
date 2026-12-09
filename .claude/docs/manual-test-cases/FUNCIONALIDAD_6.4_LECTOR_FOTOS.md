# 📋 MANUAL TEST CASES - Funcionalidad 6.4: Lector de Fotos de la Galería

**Versión:** 1.0.0
**Funcionalidad:** Fotos a pantalla completa + lectura automática con IA de visión
**Plataforma:** Android 7.0+ (API 24+)
**Total Test Cases:** 22 (15 P0 + 7 P1)

---

## 🔧 Prerequisitos

- Dispositivo físico Android (idealmente uno con Android 13+ y otro con Android ≤12)
- `claudeApiKey` configurada en `lib/config/secrets.dart` (o `vision.env.json`, ver doc principal)
- Conexión a internet
- En la galería, al menos:
  - 1 captura de pantalla de un chat de WhatsApp
  - 1 foto de personas / paisaje
  - 1 foto o captura de resultados de análisis clínicos (con rangos de referencia)
  - 1 foto de un informe médico o documento con texto
- TalkBack: probar los casos marcados con 🦻 con TalkBack **activado**

---

## A. Acceso y permisos

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| A1 | P0 | Abrir desde botón | En la pantalla principal toca **"Leer mis fotos"** | Se abre "Mis fotos". Primera vez: aparece el diálogo de permiso del sistema |
| A2 | P0 | Abrir por voz | Mantén el micrófono y di *"leer mis fotos"* | Dice *"Abriendo tus fotos..."* y abre la pantalla |
| A3 | P0 | Permiso concedido | Acepta el permiso | Se muestra la foto más reciente a pantalla completa y *"Foto 1 de N"* |
| A4 | P0 | Permiso denegado | Deniega el permiso | Diálogo accesible + voz *"Necesito permiso para ver tus fotos..."*. Tras cerrar: botones **Abrir configuración** y **Ya lo activé** |
| A5 | P1 | Recuperar permiso | Desde A4: **Abrir configuración** → activar Fotos → volver → **Ya lo activé** | Se cargan las fotos |
| A6 | P1 | Galería vacía | Dispositivo/emulador sin fotos | Mensaje *"No hay fotos en tu galería."* |

## B. Lectura automática

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| B1 | P0 | Captura de chat | Quédate 2 s en una captura de WhatsApp | Dice *"Leyendo la foto..."* y luego *"Es una captura de un chat de WhatsApp con..."* leyendo quién dice cada mensaje. Panel: **Captura de chat** |
| B2 | P0 | Foto | Quédate 2 s en una foto de personas/paisaje | Descripción breve (2-3 frases). Panel: **Fotografía**. No inventa nombres |
| B3 | P0 | Resultados médicos | Quédate 2 s en unos análisis | Dice el tipo de análisis, lee cada valor con su unidad hablada, señala valores fuera de rango y recomienda consultar al médico. Sin diagnósticos |
| B4 | P0 | Informe/documento | Quédate 2 s en un informe médico | Lee todo el texto relevante (diagnóstico, indicaciones, dosis, fechas) |
| B5 | P0 | Deslizar rápido | Pasa 5 fotos rápido (<2 s cada una) | No se lee ninguna foto ni aparece "Leyendo..." hasta detenerse |
| B6 | P0 | Cambiar mientras lee | Mientras lee una foto, pasa a la siguiente | La voz se detiene de inmediato; la nueva foto se lee tras 2 s |
| B7 | P1 | Caché | Lee una foto, pasa a otra y vuelve | La primera se repite **al instante** (sin "Leyendo...") |
| B8 | P1 | Texto sin markdown | Revisa el panel y la voz en B1-B4 | No se leen asteriscos, almohadillas ni "JSON" |

## C. Controles y accesibilidad 🦻

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| C1 | P0 | Botones | Usa **Anterior / Siguiente** | Cambian de foto; *Anterior* deshabilitado en la primera foto |
| C2 | P0 | Botón central | Observa el botón en cada estado | **Leer foto** → **Leyendo** (deshabilitado) → **Detener** (mientras habla) → **Repetir** |
| C3 | P0 | TalkBack | Con TalkBack, navega por la pantalla deslizando un dedo | Anuncia: Volver, Ocultar texto, la foto ("Foto 1 de N" + descripción), panel, Anterior, botón central, Siguiente — todos con su sugerencia |
| C4 | P1 | Ocultar texto | Toca **Ocultar texto** o toca la foto | Desaparece el panel; la foto ocupa más pantalla. Botón cambia a **Mostrar texto** |
| C5 | P1 | Texto grande | Ajustes → Tamaño de fuente al máximo | Los botones siguen legibles (el texto se ajusta, no se corta) |

## D. Errores (sin reintentos automáticos)

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| D1 | P0 | Sin internet | Modo avión → quédate en una foto | Diálogo accesible + voz *"No tienes conexión a internet..."* con **Reintentar**. Volver a la foto NO reintenta solo |
| D2 | P0 | API key inválida | Pon una key inválida en `secrets.dart` | Un solo diálogo *"Error de configuración..."*. Las siguientes fotos muestran *"Lectura automática pausada"* sin más diálogos |
| D3 | P1 | Reintentar | Desde D1, desactiva modo avión → **Reintentar** | La foto se lee correctamente |

## E. Preguntas por voz (Fase 2) 🎤

**Prerequisito:** `Secrets.elevenLabsApiKey` configurada (la misma de los comandos de voz).

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| E1 | P0 | Botón visible | Quédate en una foto hasta que se lea | Aparece **"Preguntar sobre la foto"** encima de Anterior/Siguiente. No aparece mientras la foto se está leyendo ni si falló |
| E2 | P0 | Mantener pulsado | Mantén pulsado **Preguntar**, di *"¿de qué fecha es?"* y suelta | Al pulsar se detiene la lectura y el botón cambia a **Suelta para preguntar**. Al soltar: **Pensando...**, *"Buscando la respuesta."* y la respuesta en voz alta. El panel muestra *"Tu pregunta: ..."* y la respuesta |
| E3 | P0 | Resultados médicos | En unos análisis, pregunta *"¿cuánto sale el colesterol?"* | Responde el valor con su unidad y si está fuera de rango. Sin diagnóstico; recuerda consultar al médico |
| E4 | P0 | Dato que no está | Pregunta algo que no aparece en la foto | Dice que no aparece o no se lee bien; no inventa |
| E5 | P0 | TalkBack | Con TalkBack: doble toque en **Preguntar**, habla, doble toque de nuevo | Anuncia *"Toca para preguntar"* mientras escucha; al segundo doble toque envía la pregunta y lee la respuesta |
| E6 | P0 | Pregunta de seguimiento | Tras E3, pregunta *"¿y la glucosa?"* | Entiende el contexto de la pregunta anterior |
| E7 | P1 | Sin voz | Pulsa y suelta sin hablar | *"No te escuché. Mantén pulsado el botón Preguntar mientras hablas."* Sin diálogo de error |
| E8 | P1 | Primer uso del micrófono | Con el permiso de micrófono sin conceder, mantén pulsado | Aparece el diálogo del sistema. Tras aceptar: *"Listo. Mantén pulsado el botón Preguntar mientras hablas."* La siguiente pulsación graba |
| E9 | P1 | Micrófono denegado | Deniega el permiso de micrófono | Diálogo accesible *"Necesito permiso para usar el micrófono..."* solo con **Cerrar** |
| E10 | P1 | Cambiar de foto | Mientras graba o mientras busca la respuesta, pasa a otra foto | Se cancela la grabación. Una respuesta tardía no se lee, pero aparece al volver a la foto anterior |
| E11 | P1 | Sin internet | Modo avión → haz una pregunta | Diálogo *"No tienes conexión..."* con **Reintentar**; al reintentar con conexión se responde la misma pregunta |
| E12 | P1 | Coste (caché) | Con `flutter run` abre DevTools → pestaña *Logging* (no sale en la consola ni en `flutter logs`), filtra por `AnthropicLLMClient` y haz una pregunta sobre una foto recién leída | El log muestra `cacheRead=` mayor que 0 |

## F. Ampliar foto (Fase 2) 🔍

| ID | Prioridad | Caso | Pasos | Resultado esperado |
|---|---|---|---|---|
| F1 | P0 | Ampliar | Toca **Ampliar foto** (barra superior) | La foto se amplía ×2 centrada; se puede pellizcar y mover con un dedo. Deslizar NO cambia de foto |
| F2 | P0 | Quitar zoom | Toca **Quitar zoom** | La foto vuelve a su tamaño y deslizar cambia de foto otra vez |
| F3 | P1 | Botones en zoom | Ampliado, toca **Siguiente** | Pasa a la siguiente foto, sin zoom |
| F4 | P1 | TalkBack | Con TalkBack, enfoca el botón | Anuncia *"Ampliar foto"* / *"Quitar zoom"* con su sugerencia |

---

## ✅ Resumen de cobertura

| Categoría | P0 | P1 |
|---|---|---|
| A. Acceso y permisos | 4 | 2 |
| B. Lectura automática | 6 | 2 |
| C. Controles y accesibilidad | 3 | 2 |
| D. Errores | 2 | 1 |
| E. Preguntas por voz | 6 | 6 |
| F. Ampliar foto | 2 | 2 |
| **Total** | **23** | **15** |
