package com.accessibilityapp.lamb

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Path
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Accessibility Service for simulating touch gestures
 *
 * This service allows the app to dispatch touch gestures globally,
 * enabling remote control functionality for family members to help
 * elderly users with low vision.
 *
 * It also accepts the system "share your screen" dialog for this app, so a
 * person with low vision does not have to operate it (see armCaptureAutoAccept).
 *
 * It can also restart mobile data on request (see MobileDataResetter).
 *
 * Security & Privacy:
 * - Taps only during active remote sessions, sent by the helper
 * - Reads other windows ONLY for ~15 s after the user asks to share the
 *   screen, and only System UI's capture dialog whose title names this app.
 *   Nothing is stored or sent
 * - User must explicitly enable in Settings > Accessibility
 *
 * Google Play Policy Compliance:
 * This is a legitimate use case for AssistanceAccessibilityService:
 * helping users with disabilities receive remote support from family.
 */
class AssistantAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "AccessibilityService"

        /**
         * Singleton instance of the service
         * Used by MainActivity to dispatch gestures
         */
        private var instance: AssistantAccessibilityService? = null

        /**
         * Gets the current service instance if available
         * @return Service instance or null if not enabled
         */
        fun getInstance(): AssistantAccessibilityService? = instance

        /**
         * Checks if the accessibility service is currently enabled
         * @return true if service is running, false otherwise
         */
        fun isServiceEnabled(): Boolean = instance != null

        // ---- Aceptar el diálogo de captura de pantalla ----

        private const val AUTO_TAG = "CaptureAutoAccept"
        private const val SYSTEM_UI = "com.android.systemui"
        private const val DIALOG_ID = "$SYSTEM_UI:id/screen_share_permission_dialog"
        private const val TITLE_ID = "$SYSTEM_UI:id/screen_share_dialog_title"
        private const val MODE_ID = "$SYSTEM_UI:id/screen_share_mode_options"
        private const val CONFIRM_ID = "android:id/button1"

        /** Hasta cuándo se puede aceptar el diálogo (ms de uptime); 0 = nunca */
        @Volatile
        private var autoAcceptUntil = 0L

        /**
         * Se llama justo antes de pedir la captura, cuando **el propio usuario**
         * ha pulsado "Compartir pantalla". Solo durante [windowMs] el servicio
         * mira las ventanas del sistema y acepta el diálogo de captura de esta
         * app; el resto del tiempo no lee nada de otras apps.
         */
        fun armCaptureAutoAccept(windowMs: Long = 15_000) {
            autoAcceptUntil = SystemClock.uptimeMillis() + windowMs
            instance?.resetAutoAccept()
            Log.d(AUTO_TAG, "Armed for ${windowMs}ms (service connected: ${instance != null})")
        }

        fun disarmCaptureAutoAccept() {
            autoAcceptUntil = 0L
        }
    }

    /** Pasos del diálogo: elegir "toda la pantalla" y confirmar */
    private enum class Step { OPEN_MODE_MENU, PICK_ENTIRE_SCREEN, CONFIRM, DONE }

    /** Reinicia los datos móviles pulsando el icono del panel rápido (a petición del usuario) */
    val mobileDataResetter: MobileDataResetter by lazy { MobileDataResetter(this) }

    /** Lee qué chats de WhatsApp tienen mensajes sin leer (a petición del usuario) */
    val whatsAppUnreadReader: WhatsAppUnreadReader by lazy { WhatsAppUnreadReader(this) }

    /** Pulsa los cuadros del instalador al actualizar lamb (solo un rato tras pedirlo el usuario) */
    val appUpdateConfirmer: AppUpdateConfirmer by lazy { AppUpdateConfirmer(this) }

    private var step = Step.OPEN_MODE_MENU
    private var lastActionAt = 0L

    /** Texto del selector antes de cambiarlo, para comprobar que cambió */
    private var modeTextBefore: String? = null
    private val handler = Handler(Looper.getMainLooper())

    /**
     * Tras cada acción el diálogo se redibuja; no siempre llega un evento
     * después, así que se vuelve a mirar solo un poco más tarde.
     */
    private val recheck = Runnable { onAutoAcceptTick() }

    private fun scheduleRecheck() {
        handler.removeCallbacks(recheck)
        if (SystemClock.uptimeMillis() < autoAcceptUntil) handler.postDelayed(recheck, 500)
    }

    private fun onAutoAcceptTick() {
        if (SystemClock.uptimeMillis() > autoAcceptUntil) return
        try {
            advanceAutoAccept()
        } catch (e: Exception) {
            Log.w(AUTO_TAG, "Auto-accept failed, leaving the dialog to the user", e)
            autoAcceptUntil = 0L
        }
    }

    private fun resetAutoAccept() {
        step = Step.OPEN_MODE_MENU
        lastActionAt = 0L
        modeTextBefore = null
    }


    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        // Ver también las vistas que Android marca como "no importantes" (el interruptor
        // de "Instalar apps desconocidas" de Samsung es una). Hecho aquí además de en el
        // XML porque un servicio ya activado no vuelve a leer las banderas del XML
        // Si se estaba actualizando la app, seguir pulsando el instalador ("Abrir")
        appUpdateConfirmer.resumeIfArmed()
        serviceInfo = serviceInfo?.apply {
            flags = flags or AccessibilityServiceInfo.FLAG_INCLUDE_NOT_IMPORTANT_VIEWS
        }
        Log.d(TAG, "Accessibility Service connected and ready")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || SystemClock.uptimeMillis() > autoAcceptUntil) return
        if (event.packageName?.toString() != SYSTEM_UI) return
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED
        ) return
        // Ante cualquier sorpresa no se toca nada: el usuario ve el diálogo normal
        onAutoAcceptTick()
    }

    /**
     * Un paso cada vez (el diálogo cambia entre pasos y llegan eventos nuevos):
     * 1. Si hay selector de modo, abrirlo.
     * 2. En el menú, elegir la 2.ª opción ("Compartir toda la pantalla").
     * 3. Pulsar el botón de confirmar ("Compartir pantalla" / "Iniciar ahora").
     *
     * Solo actúa si el diálogo es el de captura **y su título nombra a esta app**.
     */
    private fun advanceAutoAccept() {
        if (step == Step.DONE) return
        val now = SystemClock.uptimeMillis()
        if (now - lastActionAt < 400) {  // dejar que el diálogo se redibuje
            scheduleRecheck()
            return
        }

        val roots = windows.mapNotNull { it.root }.filter {
            it.packageName?.toString() == SYSTEM_UI
        }
        val dialog = roots.firstNotNullOfOrNull { findById(it, DIALOG_ID) }

        // Paso 2: el menú del selector es otra ventana (lista con 2 opciones)
        if (step == Step.PICK_ENTIRE_SCREEN) {
            val options = roots.firstNotNullOfOrNull { menuOptions(it) }
            if (options != null) {
                if (options.size != 2) return giveUpClosingMenu("unexpected menu with ${options.size} options")
                Log.d(AUTO_TAG, "Picking entire screen")
                if (!options[1].performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    return giveUpClosingMenu("could not pick entire screen")
                }
                step = Step.CONFIRM
                lastActionAt = now
                scheduleRecheck()
            } else {
                scheduleRecheck()
            }
            return
        }

        if (dialog == null) return scheduleRecheck()
        val title = findById(dialog, TITLE_ID)?.text?.toString().orEmpty()
        val appName = applicationInfo.loadLabel(packageManager).toString()
        if (!title.contains(appName, ignoreCase = true)) {
            return giveUp("dialog is not for this app")
        }

        if (step == Step.OPEN_MODE_MENU) {
            val mode = findById(dialog, MODE_ID)
            if (mode == null) {
                // Android sin selector (14 o anterior): solo hay que confirmar
                step = Step.CONFIRM
            } else {
                modeTextBefore = modeText(mode)
                Log.d(AUTO_TAG, "Opening share mode menu")
                if (!mode.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    return giveUp("could not open share mode menu")
                }
                step = Step.PICK_ENTIRE_SCREEN
                lastActionAt = now
                scheduleRecheck()
                return
            }
        }

        if (step == Step.CONFIRM) {
            // Si se eligió una opción, el selector debe mostrar otra cosa;
            // si no cambió (otro orden de opciones), mejor no confirmar
            val before = modeTextBefore
            if (before != null) {
                val now = findById(dialog, MODE_ID)?.let { modeText(it) }
                if (now == null) return scheduleRecheck()
                if (now == before) return giveUp("share mode did not change")
            }
            val confirm = findById(dialog, CONFIRM_ID) ?: return scheduleRecheck()
            Log.d(AUTO_TAG, "Confirming")
            if (!confirm.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                return giveUp("could not confirm")
            }
            step = Step.DONE
            autoAcceptUntil = 0L
            Log.d(AUTO_TAG, "Screen capture accepted automatically")
        }
    }

    private fun giveUp(reason: String) {
        Log.w(AUTO_TAG, "Not accepting automatically: $reason")
        autoAcceptUntil = 0L
    }

    /** Se rinde dejando el aviso como estaba: cierra el menú desplegable */
    private fun giveUpClosingMenu(reason: String) {
        performGlobalAction(GLOBAL_ACTION_BACK)
        giveUp(reason)
    }

    /** Texto que muestra el selector (está en su primer hijo de texto) */
    private fun modeText(mode: AccessibilityNodeInfo): String? {
        mode.text?.toString()?.let { return it }
        for (i in 0 until mode.childCount) {
            mode.getChild(i)?.text?.toString()?.let { return it }
        }
        return null
    }

    private fun findById(root: AccessibilityNodeInfo, id: String): AccessibilityNodeInfo? =
        root.findAccessibilityNodeInfosByViewId(id).firstOrNull()

    /** Opciones pulsables del menú desplegable del selector (ListView) */
    private fun menuOptions(root: AccessibilityNodeInfo): List<AccessibilityNodeInfo>? {
        val list = findByClass(root, "android.widget.ListView") ?: return null
        return (0 until list.childCount).mapNotNull { list.getChild(it) }.filter { it.isClickable }
    }

    private fun findByClass(node: AccessibilityNodeInfo, className: String): AccessibilityNodeInfo? {
        if (node.className?.toString() == className) return node
        for (i in 0 until node.childCount) {
            val found = node.getChild(i)?.let { findByClass(it, className) }
            if (found != null) return found
        }
        return null
    }

    override fun onInterrupt() {
        Log.w(TAG, "Accessibility Service interrupted")
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
        Log.d(TAG, "Accessibility Service destroyed")
    }

    /**
     * Simulates a tap gesture at the specified screen coordinates
     *
     * @param x X coordinate in pixels
     * @param y Y coordinate in pixels
     * @return true if gesture was dispatched successfully, false otherwise
     */
    fun simulateTap(x: Float, y: Float): Boolean {
        Log.d(TAG, "Simulating tap at ($x, $y)")

        try {
            // Create a path for the tap gesture (single point)
            val path = Path().apply {
                moveTo(x, y)
            }

            // Create gesture description (100ms tap duration)
            val gesture = GestureDescription.Builder()
                .addStroke(GestureDescription.StrokeDescription(path, 0, 100))
                .build()

            // Dispatch the gesture
            val result = dispatchGesture(gesture, object : GestureResultCallback() {
                override fun onCompleted(gestureDescription: GestureDescription) {
                    Log.d(TAG, "Tap gesture completed successfully at ($x, $y)")
                }

                override fun onCancelled(gestureDescription: GestureDescription) {
                    Log.w(TAG, "Tap gesture was cancelled at ($x, $y)")
                }
            }, null)

            if (!result) {
                Log.e(TAG, "Failed to dispatch tap gesture at ($x, $y)")
            }

            return result
        } catch (e: Exception) {
            Log.e(TAG, "Exception while simulating tap at ($x, $y)", e)
            return false
        }
    }

    /**
     * Long press (touch and hold) at the given coordinates.
     * Android opens context menus / selection mode after ~500 ms, so we hold 700 ms.
     */
    fun simulateLongPress(x: Float, y: Float): Boolean = dispatchStroke(x, y, x, y, 700, "long press")

    /**
     * Swipe / scroll gesture from (x1, y1) to (x2, y2).
     *
     * @param durationMs time the finger takes; short = flick, long = slow drag
     */
    fun simulateSwipe(x1: Float, y1: Float, x2: Float, y2: Float, durationMs: Long): Boolean =
        dispatchStroke(x1, y1, x2, y2, durationMs, "swipe")

    private fun dispatchStroke(
        x1: Float, y1: Float, x2: Float, y2: Float, durationMs: Long, what: String
    ): Boolean {
        Log.d(TAG, "Simulating $what ($x1, $y1) -> ($x2, $y2) in ${durationMs}ms")
        return try {
            val path = Path().apply {
                moveTo(x1, y1)
                // A zero-length lineTo is rejected by some devices: only draw it when moving
                if (x1 != x2 || y1 != y2) lineTo(x2, y2)
            }
            val gesture = GestureDescription.Builder()
                .addStroke(GestureDescription.StrokeDescription(path, 0, durationMs.coerceIn(50, 5000)))
                .build()
            dispatchGesture(gesture, object : GestureResultCallback() {
                override fun onCancelled(gestureDescription: GestureDescription) {
                    Log.w(TAG, "$what gesture was cancelled")
                }
            }, null)
        } catch (e: Exception) {
            Log.e(TAG, "Exception while dispatching $what", e)
            false
        }
    }

    /**
     * Phone buttons the person helping can press from the browser.
     * Only these names are accepted; anything else returns false.
     */
    fun performRemoteButton(name: String): Boolean {
        val action = when (name) {
            "back" -> GLOBAL_ACTION_BACK
            "home" -> GLOBAL_ACTION_HOME
            "recents" -> GLOBAL_ACTION_RECENTS
            "notifications" -> GLOBAL_ACTION_NOTIFICATIONS
            "volume_up" -> return adjustVolume(AudioManager.ADJUST_RAISE)
            "volume_down" -> return adjustVolume(AudioManager.ADJUST_LOWER)
            else -> {
                Log.w(TAG, "Unknown remote button: $name")
                return false
            }
        }
        Log.d(TAG, "Remote button: $name")
        return performGlobalAction(action)
    }

    /** Media volume one step, showing Android's volume bar so the user sees it. */
    private fun adjustVolume(direction: Int): Boolean = try {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
        true
    } catch (e: Exception) {
        Log.e(TAG, "Failed to adjust volume", e)
        false
    }

    private fun focusedField(): AccessibilityNodeInfo? {
        val field = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
        return if (field != null && field.isEditable) field else null
    }

    /**
     * Writes [text] in the text field that has the cursor.
     * [replace]: change the whole field; otherwise insert where the cursor is.
     * The text itself is never logged (it may be private).
     */
    fun typeText(text: String, replace: Boolean): Boolean {
        val field = focusedField() ?: run {
            Log.w(TAG, "Remote text: no text field has the cursor")
            return false
        }
        val hint = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && field.isShowingHintText
        val current = if (hint) "" else field.text?.toString() ?: ""

        val newText: String
        val cursor: Int
        if (replace) {
            newText = text
            cursor = text.length
        } else {
            val s = field.textSelectionStart.takeIf { it >= 0 } ?: current.length
            val e = field.textSelectionEnd.takeIf { it >= 0 } ?: s
            val from = minOf(s, e).coerceIn(0, current.length)
            val to = maxOf(s, e).coerceIn(0, current.length)
            newText = current.substring(0, from) + text + current.substring(to)
            cursor = from + text.length
        }

        val setText = Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, newText)
        }
        if (!field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, setText)) return false

        val selection = Bundle().apply {
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, cursor)
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, cursor)
        }
        field.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, selection)
        return true
    }

    /** The keyboard's Enter key (search / send) in the field that has the cursor. */
    fun pressEnter(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return false
        val field = focusedField() ?: return false
        return field.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
    }
}
