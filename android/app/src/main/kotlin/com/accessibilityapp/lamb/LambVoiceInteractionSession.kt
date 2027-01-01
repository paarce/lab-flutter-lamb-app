package com.accessibilityapp.lamb

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.service.voice.VoiceInteractionSession
import android.util.Log

/**
 * El usuario invocó al asistente: se abre lamb y se le pide que escuche. La sesión no
 * muestra ninguna pantalla propia (se oculta enseguida): todo ocurre en la app.
 */
class LambVoiceInteractionSession(context: Context) : VoiceInteractionSession(context) {

    override fun onShow(args: Bundle?, showFlags: Int) {
        super.onShow(args, showFlags)
        Log.d(TAG, "Assistant invoked (flags=$showFlags): opening lamb to listen")
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            )
            putExtra(AssistantBridge.EXTRA_LISTEN, true)
        }
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Could not open lamb from the assistant", e)
            // Aunque no se abra, la petición queda pendiente para cuando se abra la app
            AssistantBridge.request()
        }
        hide()
    }

    private companion object {
        const val TAG = "LambAssistant"
    }
}
