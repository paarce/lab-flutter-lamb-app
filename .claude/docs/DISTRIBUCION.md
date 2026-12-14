# Distribución de la app (Firebase App Distribution)

Registro de cómo se publica una versión y de cómo la vive quien la instala. Escrito tras la
primera prueba real de instalación (10 dic 2026, Samsung con Android 16).

## Publicar una versión (desarrollador)

```bash
scripts/release.sh --skip-tests --group family --notes "Frase corta para el usuario"
```

- `--skip-tests` mientras sigan los 2 tests que ya fallaban (`widget_test.dart`, `requestHelp`).
- `--group` es el **alias** del grupo (no el nombre visible). Si Firebase responde 404 al
  repartir, el grupo no existe en ese proyecto: `firebase appdistribution:group:list --project lamb-dev-36c91`.
- `--no-bump` reintenta el reparto sin subir el build number (Firebase reconoce el mismo binario).
- El script cambia `pubspec.yaml` (build number): **hay que commitearlo**.
- Las notas se convierten a texto plano (App Distribution no interpreta Markdown). Por defecto
  salen del CHANGELOG, que es técnico: para usuarios reales, usar `--notes`.

### Configuración inicial (una vez)
Keystore fuera del repo (`~/.lamb-signing/lamb-release.jks`, **con copia de seguridad**) +
`android/key.properties` + App Distribution activado + grupo con testers + `firebase login`.
Detalle en README, sección "Distribución".

### Errores que ya nos pasaron
- **Grupo creado en otra cuenta/proyecto de Firebase** → 404 "Requested entity was not found".
  Comprobar que la CLI y la consola apuntan al mismo proyecto (`lamb-dev-36c91`).
- Un grupo sin testers no se conserva: añadir al menos un correo.

## Instalar la app (lo que vive el usuario)

Flujo real, con sus fricciones:

1. Llega un **correo de invitación** como tester.
2. Se abre una página: inicia sesión con su cuenta Google y acepta ser tester.
3. La página ofrece descargar el APK directamente y, además, pide **permiso de notificaciones
   del navegador**. No hace falta: se puede denegar.
4. La página sugiere instalar la app **App Tester** (el cliente de Firebase que lista las apps
   a probar y avisa de versiones nuevas). Se instala desde ahí.
5. Dentro de App Tester se toca descargar lamb. Android pide **permitir a App Tester instalar
   apps** (orígenes desconocidos para esa app). Se concede y se instala lamb.
6. Al abrir lamb, pide los permisos (micrófono, contactos, fotos, notificaciones) sin problema.
7. **Accesibilidad**: Ajustes no deja activarla ("ajuste restringido", Android 13+, porque la app
   no viene de una tienda). Aparece un aviso con dos opciones: cerrar, o ir a una página que
   explica el riesgo y cómo habilitarlo.
8. Camino que hay que seguir: **Ajustes → Aplicaciones → lamb → ⋮ (arriba a la derecha) →
   "Permitir ajustes restringidos"**; después **Ajustes → Accesibilidad → Aplicaciones
   instaladas → lamb → Activar**.

Son ~8 pasos con dos pantallas del sistema que asustan. Solo se hacen una vez por teléfono,
y la instalación la hará quien ayuda (familiar), no el usuario mayor.

### Ideas anotadas
- **No meter un tutorial dentro de la app**: cuando se llega a esos pasos ya se está dentro, y es
  una sola vez. Más útil una **guía de instalación de una página para el familiar** (con
  capturas), fuera de la app, para enviarla junto a la invitación.
- La pantalla "Estado del teléfono" ya explica el paso 8 de accesibilidad y el de ajustes
  restringidos; si en la prueba real faltó algo, ajustarla ahí.
- **Google Play (prueba interna)** eliminaría los pasos 4, 5 y 8 (App Tester, orígenes
  desconocidos y ajustes restringidos) y actualizaría solo. Requiere subir `targetSdk` (hoy 33).
  Es el siguiente salto si la instalación asusta a los testers.

## Versiones publicadas

| Versión | Fecha | Contenido |
|---|---|---|
| 1.0.0+4 | 10 dic 2026 | Primera versión: menú numerado, WhatsApp, lector de fotos |
| 1.0.0+5 | 14 dic 2026 | Salud (cámara guiada, informes, recetas y medicinas, con y sin internet), buscar en YouTube, "Ponme al día", reiniciar datos móviles, voz sin internet. **Cambian números del menú** (Asistencia y Configuración). APK de 128 MB (+30 MB por el reconocimiento de texto). Primera prueba real de **actualización** |

Se publicó desde `main` con `scripts/release.sh --group family --notes "..."` (con los tests; ya no hace
falta `--skip-tests`). No incluye "Chats sin leer" (PR #23: la lectura de WhatsApp no está verificada).

## Actualizar: prueba con 1.0.0+5 (anotar resultados)

Qué mirar y apuntar aquí, en el Samsung de pruebas y en el teléfono del usuario real:

| Pregunta | Resultado |
|---|---|
| ¿Llega el correo de la versión nueva? ¿Cuánto tarda? | |
| ¿App Tester avisa con una notificación? | |
| ¿Cuántos toques desde que llega el aviso hasta tener la versión nueva instalada? | |
| ¿Pide otra vez "permitir instalar apps" a App Tester? | |
| ¿Se instala encima sin desinstalar (misma firma)? | |
| ¿La **accesibilidad sigue activada** (no pide "ajustes restringidos" de nuevo)? | |
| ¿Se conservan los datos (contactos recientes, ajustes, registro de voz)? | |
| ¿Los permisos (micrófono, cámara, fotos, contactos) siguen concedidos? Nota: **cámara** es un permiso nuevo en esta versión | |
| ¿Cuánto tarda la descarga de 128 MB en el teléfono del usuario? | |
| ¿La app abre bien tras actualizar, sin pantalla de bienvenida de nuevo? | |

## Actualizar (hipótesis de partida)

Hipótesis a verificar con una segunda versión:
- ¿App Tester avisa con una notificación? ¿Y el correo? (el usuario denegó las notificaciones
  del navegador, no las de App Tester).
- ¿La actualización se instala encima sin pedir otra vez los ajustes restringidos ni desactivar el
  servicio de accesibilidad? (Instalar encima con la misma firma no debería desactivarlo.)
- ¿Se conservan los datos (contactos recientes, ajustes)?
- ¿Cuántos toques necesita un familiar para actualizar?
- Valorar un **aviso de "hay versión nueva" dentro de lamb** (BACKLOG 12).
