package com.accessibilityapp.lamb

import android.content.Intent
import android.speech.RecognitionService
import android.speech.SpeechRecognizer

/**
 * Android exige que un asistente declare un servicio de reconocimiento de voz, o no sale en
 * la lista de asistentes. lamb no reconoce voz por aquí (lo hace dentro de la app con
 * ElevenLabs o el motor del teléfono): este servicio solo contesta "no disponible".
 */
class LambRecognitionService : RecognitionService() {
    override fun onStartListening(recognizerIntent: Intent?, listener: Callback?) {
        try {
            listener?.error(SpeechRecognizer.ERROR_CLIENT)
        } catch (_: Exception) {
            // El cliente ya no está
        }
    }

    override fun onCancel(listener: Callback?) {}

    override fun onStopListening(listener: Callback?) {}
}
