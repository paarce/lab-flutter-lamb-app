# Control remoto desde el navegador: botones, deslizar y mantener pulsado

**Preparación:** abrir una sesión desde el móvil (Compartir pantalla), conectar desde el visor web (`flutter run -d chrome --target lib/main_web.dart`). Servicio de accesibilidad activado en el móvil.

| # | Qué hacer en el visor | Resultado esperado en el móvil |
|---|---|---|
| 1 | Pulsar **Atrás** dentro de una app con pantalla anterior | Vuelve a la pantalla anterior |
| 2 | Pulsar **Inicio** | Va a la pantalla de inicio de Android |
| 3 | Pulsar **Recientes** | Se abre la vista de apps recientes; pulsar otra vez Atrás la cierra |
| 4 | Pulsar **Notificaciones** | Se baja el panel de notificaciones; **Atrás** lo cierra |
| 5 | Arrastrar hacia arriba sobre una lista larga (ajustes, contactos) | La lista se desplaza como con el dedo |
| 6 | Rueda del ratón hacia abajo / arriba sobre la lista | Se desplaza un cuarto de pantalla por giro; girar muy rápido no satura el teléfono |
| 7 | Mantener pulsado sobre un icono de la pantalla de inicio | Aparece su menú contextual |
| 8 | Toque normal sobre un botón | Se pulsa (como antes) |
| 9 | Arrastrar saliéndose del vídeo por una franja negra | El deslizamiento termina en el borde de la pantalla del móvil |
| 10 | Con el servicio de accesibilidad desactivado, pulsar un botón | No hace nada y la sesión sigue (queda en el registro) |
| 12 | Pulsar **Subir volumen** / **Bajar volumen** con música o un vídeo sonando | Sube / baja un escalón y aparece la barra de volumen en el teléfono |
| 13 | **Escribir** → tocar un campo en el teléfono (ej. buscador de Chrome) → escribir "hola ñandú ¿qué tal?" → **Insertar** | El texto aparece donde estaba el cursor, con tildes; el cuadro del visor se vacía |
| 14 | Con texto ya en el campo y el cursor en medio, **Insertar** | Se mete en el cursor sin borrar lo demás |
| 15 | **Reemplazar** con otro texto / con el cuadro vacío | Cambia todo el campo / lo borra |
| 16 | **Intro** en el buscador | Lanza la búsqueda |
| 17 | **Insertar** sin ningún campo con el cursor | No pasa nada y la sesión sigue |
| 18 | Conectar el visor a una sesión nueva | El teléfono dice *"Tu familiar se ha conectado y puede ver y manejar tu pantalla. No toques la pantalla hasta que te avise."* |
| 19 | **Hablar** → "No toques la pantalla, te estoy ayudando." | El teléfono lo dice en voz alta y aparece en letra grande bajo el estado: "Tu familiar dice:" |
| 20 | **Hablar** → escribir un mensaje propio → **Decir** | Igual; un mensaje nuevo sustituye al anterior (también la voz) |
| 21 | Terminar la sesión | El recuadro del mensaje desaparece |
| 11 | Botones con la sesión sin conectar | Aparecen desactivados |

**Accesibilidad del visor:** cada botón anuncia "Atrás del teléfono", etc. (TalkBack/lector del navegador) y mide 56 px de alto con texto de 18.
