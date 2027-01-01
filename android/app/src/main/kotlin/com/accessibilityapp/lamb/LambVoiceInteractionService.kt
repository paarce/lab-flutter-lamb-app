package com.accessibilityapp.lamb

import android.service.voice.VoiceInteractionService

/**
 * Hace que lamb pueda elegirse como **asistente digital** del teléfono (Ajustes →
 * Aplicaciones → Aplicaciones predeterminadas → Asistente digital). Con eso, la
 * pulsación larga del botón de encendido (o el gesto de la esquina) abre lamb ya
 * escuchando, como haría Siri.
 *
 * No hace nada más: al invocarlo, el sistema crea una sesión ([LambVoiceInteractionSession]).
 */
class LambVoiceInteractionService : VoiceInteractionService()
