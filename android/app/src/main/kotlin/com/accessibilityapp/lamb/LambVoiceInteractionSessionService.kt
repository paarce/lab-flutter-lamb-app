package com.accessibilityapp.lamb

import android.os.Bundle
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService

/** Crea la sesión cada vez que el usuario invoca al asistente */
class LambVoiceInteractionSessionService : VoiceInteractionSessionService() {
    override fun onNewSession(args: Bundle?): VoiceInteractionSession =
        LambVoiceInteractionSession(this)
}
