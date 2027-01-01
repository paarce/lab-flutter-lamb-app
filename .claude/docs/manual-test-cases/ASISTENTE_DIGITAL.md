# Asistente digital: mantener pulsado el botón de encendido (caso de prueba manual)

**Qué es:** lamb se elige como "Aplicación de asistente digital" y la pulsación larga del botón de encendido
(o el gesto de la esquina) abre lamb ya escuchando. **Sin probar en un teléfono** hasta ahora (verificado: compila y el
manifiesto está bien).

## Preparar (una vez)
1. Ajustes → Aplicaciones → Aplicaciones predeterminadas → **Aplicación de asistente digital** → **lamb**
   (si no sale en la lista: revisar los nombres de clase en `voice_interaction_service.xml`).
2. **Samsung:** Ajustes → Funciones avanzadas → **Botón lateral** → Pulsación larga → **Activar el asistente digital**.
3. Comprobar en lamb: **Estado del teléfono → "Botón de encendido para hablar"** pasa a concedido.

Atajo por línea de comandos (sin tocar Ajustes):
```bash
adb shell settings put secure assistant com.accessibilityapp.lamb/com.accessibilityapp.lamb.LambVoiceInteractionService
adb shell settings put secure voice_interaction_service com.accessibilityapp.lamb/com.accessibilityapp.lamb.LambVoiceInteractionService
adb shell input keyevent KEYCODE_ASSIST       # equivale a invocar al asistente
# volver atrás:
adb shell settings delete secure assistant; adb shell settings delete secure voice_interaction_service
```

| # | P | Caso | Pasos | Resultado esperado |
|---|---|------|-------|--------------------|
| A1 | P0 | lamb sale en la lista de asistentes | Preparar 1 | Aparece **lamb** y se puede elegir |
| A2 | P0 | App cerrada | Cerrar lamb del todo, mantener pulsado el botón de encendido | Se abre lamb, **vibra**, el botón de voz pasa a "escuchando" sin tocar nada |
| A3 | P0 | Decir una orden | Tras A2, decir "qué hora es" y callar | A los ~1,6 s de callar se procesa sola y lo dice |
| A4 | P0 | App abierta en otra pantalla | Entrar en Salud o Configuración, mantener pulsado el botón | Vuelve al **menú principal** y escucha |
| A5 | P0 | App en segundo plano | Inicio, mantener pulsado el botón | lamb vuelve al primer plano y escucha (una sola vez) |
| A6 | P0 | No decir nada | Invocar y callar | A los 10 s: *"No te he oído. Inténtalo de nuevo."* |
| A7 | P1 | Con Compartir pantalla abierto | Invocar con la sesión en marcha | Vuelve al menú, la sesión **sigue** (aviso rojo) y escucha |
| A8 | P1 | Botón de siempre | Mantener pulsado el botón de voz de la pantalla | Igual que antes: solo escucha mientras se mantiene y no se corta solo |
| A9 | P1 | Pantalla bloqueada | Mantener pulsado con el teléfono bloqueado | No abre nada sin desbloquear (`supportsLaunchVoiceAssistFromKeyguard=false`) |
| A10 | P1 | Sin internet | Invocar sin internet | Escucha con el motor del teléfono (frases sencillas) |
| A11 | P1 | Reinstalar | Instalar con `adb install -r` | Comprobar si el asistente elegido **se mantiene** (un informe dice que se pierde) |
| A12 | P2 | Otro asistente | Cambiar de nuevo a Gemini | El botón vuelve a Gemini; lamb no interfiere |
