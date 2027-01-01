package com.accessibilityapp.lamb

import android.content.Intent

/**
 * Puente entre "el sistema pidió el asistente" (pulsación larga del botón de encendido,
 * deslizar desde una esquina, `adb shell input keyevent KEYCODE_ASSIST`) y la pantalla
 * de Flutter, que empieza a escuchar.
 *
 * La petición queda **pendiente** hasta que Flutter la recoge (`consume`): así no se pierde
 * si la app estaba cerrada y aún está arrancando.
 */
object AssistantBridge {
    /** Extra con el que el asistente abre la app */
    const val EXTRA_LISTEN = "lamb_listen"

    @Volatile
    private var pending = false

    /** La pone MainActivity cuando Flutter ya puede recibir avisos (app abierta) */
    @Volatile
    var onRequest: (() -> Unit)? = null

    fun request() {
        pending = true
        onRequest?.invoke()
    }

    /** `true` una sola vez por petición */
    fun consume(): Boolean {
        val was = pending
        pending = false
        return was
    }

    /** ¿Lo que abrió la app es una petición de asistente? */
    fun isAssistIntent(intent: Intent?): Boolean =
        intent != null && (
            intent.action == Intent.ACTION_ASSIST ||
                intent.action == Intent.ACTION_VOICE_COMMAND ||
                intent.getBooleanExtra(EXTRA_LISTEN, false)
            )
}
