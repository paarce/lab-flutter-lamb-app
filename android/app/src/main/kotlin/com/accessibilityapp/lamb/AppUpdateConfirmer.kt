package com.accessibilityapp.lamb

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Pulsa los cuadros del sistema que aparecen al instalar una actualización de lamb
 * ("¿Quieres actualizar esta aplicación?" → Actualizar), para que quien casi no ve
 * no tenga que encontrarlos.
 *
 * Android obliga a que alguien confirme una instalación, y esta clase hace de esa
 * persona. Por eso es muy limitada:
 * - Solo actúa **un rato** ([WINDOW_MS]) después de que el usuario pide actualizar
 *   (comando o botón). Fuera de ese rato no hace nada.
 * - Solo mira las ventanas del **instalador de paquetes** (y los Ajustes si piden
 *   permitir instalar desde lamb).
 * - Solo pulsa botones de una lista cerrada (Actualizar, Instalar, Abrir...), nunca
 *   Cancelar, y no guarda ni envía nada.
 *
 * Como el instalador cierra la app al reemplazarla, este objeto desaparece con ella;
 * lo que viene después lo cuenta Flutter al abrir la app otra vez.
 */
class AppUpdateConfirmer(private val service: AccessibilityService) {

    private companion object {
        const val TAG = "AppUpdate"
        const val POLL_MS = 600L
        const val WINDOW_MS = 4 * 60_000L

        /** Instaladores de paquetes: AOSP, Google y Samsung */
        val INSTALLERS = setOf(
            "com.google.android.packageinstaller",
            "com.android.packageinstaller",
            "com.samsung.android.packageinstaller",
        )
        const val SETTINGS = "com.android.settings"

        /** Botones que se pulsan, de más a menos preferente. Nunca "cancelar". */
        val ACCEPT = listOf("actualizar", "update", "instalar", "install", "abrir", "open")

        /**
         * Cuadro del SDK de Firebase dentro de lamb: "Instalación desde fuentes desconocidas"
         * (CANCELAR / AJUSTES). Solo se pulsa AJUSTES, y solo si el cuadro habla de eso.
         */
        val OWN_DIALOG_HINTS = listOf("fuentes desconocidas", "unknown sources", "unknown apps")
        val OWN_DIALOG_BUTTONS = listOf("ajustes", "settings")

        /** Cuántas veces se vuelve atrás desde Ajustes hasta que el SDK retoma la instalación */
        const val MAX_BACKS = 6
        const val KEY_ARMED_UNTIL = "confirmer_armed_until"

        /** Frases del permiso "instalar apps desconocidas" de Ajustes */
        val UNKNOWN_SOURCES = listOf(
            "apps desconocidas", "fuentes desconocidas", "esta fuente", "unknown apps",
            "unknown sources", "this source",
        )
    }

    private val handler = Handler(Looper.getMainLooper())
    private var until = 0L
    private var lastSignature = ""
    private var lastClickAt = 0L
    private var settingsHandled = false
    private var backs = 0
    private var lastOverview = ""
    private var lastSettingsState = ""
    private var lastBackAt = 0L

    private val tick = Runnable { onTick() }

    private val prefs get() = service.getSharedPreferences("lamb_update", android.content.Context.MODE_PRIVATE)

    fun start() {
        // El instalador cierra lamb al reemplazarla: se guarda hasta cuándo actuar para
        // retomarlo cuando el servicio se vuelva a conectar y pulsar "Abrir"
        prefs.edit().putLong(KEY_ARMED_UNTIL, System.currentTimeMillis() + WINDOW_MS).apply()
        arm(WINDOW_MS)
    }

    /** Tras actualizar la app el servicio se reconecta: si aún estamos en el rato, seguir */
    fun resumeIfArmed() {
        val left = prefs.getLong(KEY_ARMED_UNTIL, 0L) - System.currentTimeMillis()
        if (left > 0) {
            Log.d(TAG, "Resuming after restart, ${left / 1000}s left")
            arm(left)
        }
    }

    private fun arm(durationMs: Long) {
        until = SystemClock.uptimeMillis() + durationMs
        lastSignature = ""
        lastClickAt = 0L
        settingsHandled = false
        backs = 0
        lastBackAt = 0L
        handler.removeCallbacks(tick)
        handler.postDelayed(tick, POLL_MS)
        Log.d(TAG, "Confirmer armed for ${durationMs / 1000}s")
    }

    fun stop() {
        prefs.edit().remove(KEY_ARMED_UNTIL).apply()
        until = 0L
        handler.removeCallbacks(tick)
    }

    private fun onTick() {
        if (SystemClock.uptimeMillis() > until) {
            Log.d(TAG, "Confirmer window over")
            return
        }
        try {
            step()
        } catch (e: Exception) {
            Log.w(TAG, "Confirmer step failed", e)
        }
        handler.postDelayed(tick, POLL_MS)
    }

    private fun step() {
        val now = SystemClock.uptimeMillis()
        // Solo la ventana que tiene el foco: un cuadro viejo que aún se ve por detrás
        // no debe recibir toques (el gesto caería sobre la pantalla de delante)
        val all = service.windows
        val overview = all.joinToString(" ") { "${it.root?.packageName}:${if (it.isActive) "A" else "-"}${if (it.isFocused) "F" else "-"}" }
        if (overview != lastOverview) {
            lastOverview = overview
            Log.d(TAG, "Windows: $overview")
        }
        val roots = all.filter { it.isActive }.mapNotNull { it.root }
        for (root in roots) {
            val pkg = root.packageName?.toString() ?: continue
            when {
                pkg in INSTALLERS -> handleInstaller(root, pkg, now)
                pkg == SETTINGS -> handleSettings(root, now)
                pkg == service.packageName -> handleOwnDialog(root, now)
            }
        }
    }

    private fun handleInstaller(root: AccessibilityNodeInfo, pkg: String, now: Long) {
        val labels = mutableListOf<String>()
        collect(root, labels)
        // Una línea de registro por pantalla distinta (para ver qué cuadros salen)
        val signature = labels.joinToString("|")
        if (signature != lastSignature) {
            lastSignature = signature
            Log.d(TAG, "Installer window ($pkg): $labels")
        }
        if (now - lastClickAt < 1_200) return  // dejar que el cuadro se redibuje

        for (wanted in ACCEPT) {
            val button = findButton(root, wanted) ?: continue
            Log.d(TAG, "Clicking installer button \"$wanted\"")
            if (click(button)) {
                lastClickAt = now
                // "Abrir" es el último paso: la actualización terminó
                if (wanted == "abrir" || wanted == "open") stop()
            }
            return
        }
    }

    /** El cuadro del SDK que lleva a Ajustes a permitir instalar desde lamb */
    private fun handleOwnDialog(root: AccessibilityNodeInfo, now: Long) {
        if (now - lastClickAt < 1_200) return
        val labels = mutableListOf<String>()
        collect(root, labels)
        val text = labels.joinToString(" ").lowercase()
        if (OWN_DIALOG_HINTS.none { text.contains(it) }) return
        for (wanted in OWN_DIALOG_BUTTONS) {
            val button = findButton(root, wanted) ?: continue
            Log.d(TAG, "Own dialog: clicking \"$wanted\" ($labels)")
            if (click(button)) lastClickAt = now
            return
        }
    }

    /**
     * Si Android pide permitir a lamb instalar apps ("Instalar apps desconocidas"),
     * activa el interruptor y vuelve atrás. Solo en la pantalla de esta app.
     */
    private fun handleSettings(root: AccessibilityNodeInfo, now: Long) {
        // Ya activado: volver atrás hasta que el SDK retome la instalación (Ajustes puede
        // tener varias pantallas apiladas de antes)
        if (settingsHandled) {
            if (backs < MAX_BACKS && now - lastBackAt > 1_000) {
                backs++
                lastBackAt = now
                Log.d(TAG, "Going back from settings ($backs/$MAX_BACKS)")
                service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
            }
            return
        }
        if (now - lastClickAt < 1_200) return
        val labels = mutableListOf<String>()
        collect(root, labels)
        val text = labels.joinToString(" ").lowercase()
        val appName = service.applicationInfo.loadLabel(service.packageManager).toString().lowercase()
        val pageMatches = UNKNOWN_SOURCES.any { text.contains(it) }
        val hasName = text.contains(appName)
        val switchNode = if (pageMatches && hasName) findUncheckedSwitch(root) else null
        val settingsState = "page=$pageMatches name=$hasName($appName) switch=${switchNode != null}"
        if (settingsState != lastSettingsState) {
            lastSettingsState = settingsState
            Log.d(TAG, "Settings page: $settingsState labels=$labels")
        }
        if (!pageMatches || !hasName) return

        val switch = switchNode ?: return
        Log.d(TAG, "Allowing installs from this app: $labels")
        if (click(switch)) {
            lastClickAt = now
            settingsHandled = true
            lastBackAt = now + 600  // dar tiempo a que el interruptor cambie antes de salir
        }
    }

    private fun label(node: AccessibilityNodeInfo): String =
        (node.text ?: node.contentDescription)?.toString()?.trim() ?: ""

    private fun collect(node: AccessibilityNodeInfo, out: MutableList<String>) {
        val text = label(node)
        if (text.isNotEmpty() && out.size < 40) out.add(text.take(60))
        for (i in 0 until node.childCount) node.getChild(i)?.let { collect(it, out) }
    }

    /** Botón cuyo texto es exactamente [wanted] (sin distinguir mayúsculas) */
    private fun findButton(node: AccessibilityNodeInfo, wanted: String): AccessibilityNodeInfo? {
        val text = label(node).lowercase()
        if (text == wanted && node.isEnabled) return clickableAncestor(node)
        for (i in 0 until node.childCount) {
            val found = node.getChild(i)?.let { findButton(it, wanted) }
            if (found != null) return found
        }
        return null
    }

    private fun findUncheckedSwitch(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        if (node.isCheckable && !node.isChecked && node.isEnabled) return node
        for (i in 0 until node.childCount) {
            val found = node.getChild(i)?.let { findUncheckedSwitch(it) }
            if (found != null) return found
        }
        return null
    }

    private fun clickableAncestor(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        var current: AccessibilityNodeInfo? = node
        var depth = 0
        while (current != null && depth < 4) {
            if (current.isClickable) return current
            current = current.parent
            depth++
        }
        return node
    }

    /** Como en MobileDataResetter: si ACTION_CLICK no vale, un toque en el centro */
    private fun click(node: AccessibilityNodeInfo): Boolean {
        if (node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
        val bounds = Rect()
        node.getBoundsInScreen(bounds)
        if (bounds.isEmpty) return false
        val path = Path().apply { moveTo(bounds.exactCenterX(), bounds.exactCenterY()) }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 60))
            .build()
        return service.dispatchGesture(gesture, null, null)
    }
}
