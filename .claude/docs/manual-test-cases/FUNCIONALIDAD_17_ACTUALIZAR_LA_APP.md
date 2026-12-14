# Funcionalidad 17: buscar e instalar actualizaciones desde lamb: casos de prueba manuales

Cómo funciona: lamb usa el **SDK oficial de Firebase App Distribution** (beta) para saber si hay una versión más nueva
y descargarla. Android siempre pide confirmar una instalación; ese cuadro, el de "instalar desde fuentes desconocidas"
y el de "Aplicación actualizada" los pulsa el **servicio de accesibilidad** de lamb. Nunca actualiza por su cuenta:
solo cuando el usuario lo pide (botón **4 → 7** o voz).

Detalle técnico y lo aprendido: [DISTRIBUCION.md](../DISTRIBUCION.md) § "Actualizar desde la propia app".

## Preparación (una sola vez por proyecto)

1. **Activar "Firebase App Testers API"** en Google Cloud (el proyecto de Firebase *es* un proyecto de Google Cloud):
   https://console.cloud.google.com/apis/library/firebaseapptesters.googleapis.com?project=lamb-dev-36c91 → **Habilitar**.
   Sin esto Firebase responde `403 PERMISSION_DENIED` y lamb dice que no puede buscar actualizaciones.
2. Si la clave de API (`google-services.json`) tiene restricciones, debe permitir "Firebase App Testers API" y, si es
   "solo aplicaciones Android", incluir `com.accessibilityapp.lamb` con el SHA-1 de la firma de release.

## Preparación (una vez por teléfono)

3. **Iniciar sesión con Google** (la cuenta del tester). Lo hace quien ayuda, una vez. Ver caso A2.

## A. Buscar

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | Hay una nueva | Con una versión publicada más nueva que la instalada: 4 → 7 → **Buscar** (o "busca actualizaciones") | *"Voy a buscar si hay una versión nueva."* y luego *"Hay una versión nueva, la 6. Tú tienes la 5. Para instalarla, di 'actualiza la app', o toca 4 y luego 7."* No instala nada |
| A2 | P0 | Primera vez: iniciar sesión | En un teléfono que nunca inició sesión: **Buscar** | *"Para buscar actualizaciones necesito que inicies sesión con tu cuenta de Google..."*; se abre el navegador con **Sign in with Google**. Tras iniciar sesión, **volver a lamb** (atrás o abrir lamb) y repetir **Buscar**: ya funciona. **Sin verificar:** lamb completa el inicio de sesión sola al volver (Samsung Internet no devuelve a la app; ver DISTRIBUCION.md) |
| A3 | P0 | Ya tiene la última | Sin versión más nueva | *"Ya tienes la última versión, la 6."* |
| A4 | P1 | Sin internet | Modo avión → **Buscar** | *"No he podido buscar actualizaciones. Comprueba que tienes internet."* |
| A5 | P1 | API sin activar | Con la API desactivada | *"Falta activar un servicio de Firebase para buscar actualizaciones. Avisa a quien se encarga de la aplicación."* |
| A6 | P1 | Voz | "hay una versión nueva", "busca actualizaciones", "tengo la última versión" | Lo mismo que A1 / A3 |

## B. Instalar

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| B1 | P0 | Todo automático | 4 → 7 → **Instalar** (o "actualiza la app"), con accesibilidad activada | *"Hay una versión nueva, la 6. Voy a instalarla. No toques el teléfono: tarda un par de minutos y la aplicación se cerrará sola. Cuando termine, ábrela otra vez."* En ~1 minuto, **sin tocar nada**: descarga (avisa *"Voy por la mitad de la descarga"*), la app pasa por Ajustes y por el cuadro de Android, se actualiza y se abre sola (pulsa "Abrir") |
| B2 | P0 | Aviso al terminar | Tras B1, al abrirse lamb | *"La aplicación se ha actualizado. Ahora tienes la versión 6."* (una sola vez) |
| B3 | P0 | La accesibilidad sigue | Tras B1: Ajustes → Accesibilidad | El servicio de lamb **sigue activado** (verificado con 1.0.0+4 → +5 en el Samsung) |
| B4 | P0 | Se conservan los datos | Tras B1: abrir Mis contactos, ajustes de voz, registro de voz | Siguen ahí |
| B5 | P1 | Permiso de instalación ya concedido | Repetir con otra versión nueva | Se salta el paso de Ajustes (el permiso queda concedido) |
| B6 | P1 | Sin accesibilidad | Servicio desactivado → **Instalar** | *"No tengo el permiso de accesibilidad, así que aparecerá un aviso del teléfono. Cuando salga, toca Actualizar."* y hay que pulsar a mano |
| B7 | P1 | Cancelar | En el cuadro de Android, pulsa **Cancelar** a mano | *"La instalación se canceló. Si quieres, vuelve a pedirla."*; al reabrir lamb: *"La actualización no se completó. Sigues con la versión 5."* |
| B8 | P1 | Descarga sin internet | Modo avión justo después de empezar | *"No he podido descargar la actualización. Comprueba que tienes internet e inténtalo otra vez."* |
| B9 | P1 | Ya tiene la última | **Instalar** sin versión nueva | *"Ya tienes la última versión, la 6."* y no descarga nada |
| B10 | P0 | No pulsa fuera de su momento | Con lamb sin actualizar, abre otro cuadro de instalación cualquiera | No se pulsa nada (solo actúa unos minutos tras pedirlo, y solo en el instalador y los Ajustes de lamb) |
| B11 | P2 | TalkBack | Menú 4: opción 7 | *"Opción 7, Actualizar la app"* con *"Buscar actualización"* e *"Instalar actualización"* |

## Notas para quien lo prueba

- **Hace falta que la versión instalada tenga el número más bajo.** `versionCode` instalado < publicado.
- Un APK instalado con `adb install` de **otra firma** no se puede actualizar por encima (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`).
- El primer salto a una versión **con esta función** hay que hacerlo con App Tester o a mano: la versión anterior no la tiene.
