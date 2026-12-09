# Pruebas manuales: Permisos al iniciar y Estado del teléfono

**Plataforma:** Android (todo) e iPhone (micrófono, contactos y fotos).
Instalar con `flutter run` **no** reproduce el bloqueo de "ajustes restringidos"; para ese caso hay que instalar el APK desde un archivo (ver P7).

| # | Caso | Pasos | Resultado esperado |
|---|------|-------|--------------------|
| P1 | Primer arranque | Desinstalar la app o borrar sus datos, abrirla | La voz dice "Voy a pedirte unos permisos..."; salen los avisos de micrófono, contactos, fotos y (Android 13+) notificaciones, uno tras otro |
| P2 | Accesibilidad pendiente | Tras P1, con el servicio sin activar | Diálogo "Un último paso"; "Activar ahora" abre Ajustes en la pantalla del servicio (o en la lista de Accesibilidad) |
| P3 | "Más tarde" | En P2 pulsar "Más tarde" | Se cierra; el botón de información tiene punto rojo |
| P4 | Solo la primera vez | Cerrar y volver a abrir | No vuelve a pedir nada ni a hablar |
| P5 | Botón de la cabecera | Mirar la home | Botón con icono de información arriba a la derecha; TalkBack lo enfoca por separado del título |
| P6 | Estado del teléfono | Tocar el botón | Lista con icono + texto (Concedido / Solo en parte / Falta) y "Necesario"/"Recomendado" |
| P7 | Ajuste restringido | APK instalado desde un archivo (Android 13+): intentar activar la accesibilidad | Aparece la ayuda con el botón "Abrir información de la app"; tras permitir los ajustes restringidos se puede activar |
| P8 | Volver de Ajustes | Activar el servicio y volver a la app | La fila pasa a "Activado" sin recargar y el punto rojo desaparece |
| P9 | Permiso denegado dos veces | Denegar el micrófono dos veces, pulsar "Permitir" | El botón pasa a "Abrir Ajustes" y lleva a la pantalla de la app |
| P10 | Batería | Pulsar "Quitar restricción" | Diálogo del sistema; al aceptar, la fila pasa a Concedido |
| P11 | iPhone | Abrir la app en iPhone | Solo micrófono, contactos y fotos; sin accesibilidad ni batería |
| P12 | Letra grande | Ajustes → Tamaño de fuente al máximo | Nada se corta ni se solapa en la lista |
| P13 | Aviso del código | Control remoto → iniciar sesión | Tarjeta "Para quien ayuda" con la ruta de Ajustes; TalkBack no la lee |
| P14 | Auto-aceptar captura | Accesibilidad activada; Asistencia → Compartir pantalla, sin tocar nada más | El aviso del sistema cambia solo a "Compartir toda la pantalla" y se acepta; aparece el código y el chip rojo de grabación |
| P15 | Sin accesibilidad | Servicio desactivado; Compartir pantalla | El aviso se queda para que el usuario lo use a mano (no se acepta solo) |
| P16 | Cancelar el aviso | Pulsar Cancelar en el aviso del sistema | La app vuelve al menú de Asistencia sin mostrar ni decir ningún error |
| P17 | Forzar detención | Ajustes → Apps → lamb → Forzar detención, abrir la app | Estado del teléfono muestra la accesibilidad como pendiente |
