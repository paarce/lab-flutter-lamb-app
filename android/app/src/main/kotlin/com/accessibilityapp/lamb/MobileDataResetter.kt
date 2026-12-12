package com.accessibilityapp.lamb

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Reinicia los datos móviles (los apaga y los vuelve a encender) para que el
 * teléfono busque señal otra vez.
 *
 * Android no deja a una app normal tocar los datos móviles, así que se hace
 * como lo haría una persona: abre el panel rápido y pulsa el icono "Datos
 * móviles" con el servicio de accesibilidad.
 *
 * Privacidad: solo actúa cuando **el usuario lo pide** (comando de voz o
 * botón), solo mira las ventanas de System UI mientras dura el reinicio
 * (unos 10 s) y busca únicamente el icono de datos móviles. No guarda ni
 * envía nada.
 *
 * Resultado (código de texto, lo recibe Flutter):
 * - `ok`            apagó y volvió a encender los datos
 * - `was_off`       los datos estaban apagados: solo los encendió
 * - `panel_failed`  no se pudo abrir el panel rápido
 * - `tile_not_found` no encontró el icono de datos móviles (otra marca/idioma)
 * - `toggle_failed` el icono no cambió el estado de los datos
 * - `left_off`      los apagó y no pudo volver a encenderlos (hay que avisar)
 * - `unreadable`    no se puede leer si los datos están encendidos: no se toca nada
 * - `timeout`       tardó demasiado
 * - `busy`          ya había un reinicio en marcha
 */
class MobileDataResetter(private val service: AccessibilityService) {

    private companion object {
        const val TAG = "MobileDataResetter"
        const val SYSTEM_UI = "com.android.systemui"

        /** Textos posibles del icono, en minúsculas */
        val TILE_LABELS = listOf(
            "datos móviles", "datos moviles", "datos del móvil", "datos de celular",
            "datos celulares", "mobile data", "cellular data",
        )

        const val OPEN_PANEL_DELAY_MS = 1_200L
        const val POLL_MS = 400L
        const val OFF_PAUSE_MS = 3_000L
        const val VERIFY_MS = 1_000L
        const val MAX_FIND_ATTEMPTS = 20
        const val TOTAL_TIMEOUT_MS = 40_000L
    }

    private enum class Phase { FIND_FIRST, VERIFY_FIRST, FIND_SECOND, VERIFY_SECOND }

    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var callback: ((String) -> Unit)? = null

    private var phase = Phase.FIND_FIRST
    private var attempts = 0

    /** Estado de los datos al empezar: 1 encendidos, 0 apagados, -1 desconocido */
    private var initial = -1
    private var clicks = 0

    private val tick = Runnable { onTick() }
    private val timeout = Runnable { finish("timeout") }

    /** 1 = encendidos, 0 = apagados, -1 = no se puede leer en este teléfono */
    fun mobileDataState(): Int =
        try {
            Settings.Global.getInt(service.contentResolver, "mobile_data", -1)
        } catch (e: Exception) {
            -1
        }

    fun run(onDone: (String) -> Unit) {
        if (running) {
            onDone("busy")
            return
        }
        running = true
        callback = onDone
        phase = Phase.FIND_FIRST
        attempts = 0
        clicks = 0
        initial = mobileDataState()
        Log.d(TAG, "Reset requested. Mobile data state: $initial")

        // Sin saber si están encendidos, un doble toque podría dejarlos apagados
        if (initial == -1) {
            running = false
            callback = null
            onDone("unreadable")
            return
        }

        handler.postDelayed(timeout, TOTAL_TIMEOUT_MS)
        if (!service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_QUICK_SETTINGS)) {
            finish("panel_failed")
            return
        }
        handler.postDelayed(tick, OPEN_PANEL_DELAY_MS)
    }

    private fun onTick() {
        if (!running) return
        try {
            when (phase) {
                Phase.FIND_FIRST -> findAndClick(Phase.VERIFY_FIRST, "tile_not_found")
                Phase.VERIFY_FIRST -> verify(expected = if (initial == 0) 1 else 0, failure = "toggle_failed") {
                    if (initial == 0) {
                        finish("was_off")
                    } else {
                        // Pausa con los datos apagados antes de volver a encenderlos
                        phase = Phase.FIND_SECOND
                        attempts = 0
                        handler.postDelayed(tick, OFF_PAUSE_MS)
                    }
                }
                Phase.FIND_SECOND -> findAndClick(Phase.VERIFY_SECOND, "left_off")
                Phase.VERIFY_SECOND -> verify(expected = 1, failure = "left_off") { finish("ok") }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Reset failed", e)
            finish(if (clicks == 1 && initial != 0) "left_off" else "toggle_failed")
        }
    }

    /** Busca el icono (a veces está en la 2.ª página del panel) y lo pulsa */
    private fun findAndClick(next: Phase, notFound: String) {
        val tile = findTile()
        if (tile == null) {
            attempts++
            if (attempts == 2 || attempts == 6 || attempts == MAX_FIND_ATTEMPTS) logWindows()
            // El icono puede estar en otra página del panel: pasar de página
            if (attempts == 6 || attempts == 12) swipeToNextPage()
            if (attempts > MAX_FIND_ATTEMPTS) {
                finish(notFound)
            } else {
                handler.postDelayed(tick, POLL_MS)
            }
            return
        }
        Log.d(TAG, "Tile found (enabled=${tile.isEnabled}, clickable=${tile.isClickable}), clicking (click #${clicks + 1})")
        val clicked = click(tile)
        if (!clicked) {
            attempts++
            if (attempts > MAX_FIND_ATTEMPTS) finish(notFound) else handler.postDelayed(tick, POLL_MS)
            return
        }
        clicks++
        phase = next
        attempts = 0
        handler.postDelayed(tick, VERIFY_MS)
    }

    /**
     * Comprueba que los datos quedaron como se esperaba. Si el estado deja de
     * poder leerse (-1) se da por bueno tras una espera.
     */
    private fun verify(expected: Int, failure: String, onSuccess: () -> Unit) {
        val state = mobileDataState()
        if (state == expected || (state == -1 && attempts >= 2)) {
            onSuccess()
            return
        }
        attempts++
        when {
            attempts == 4 -> {
                // El primer toque pudo no registrarse: volver a pulsar una vez
                findTile()?.let { click(it) }
                handler.postDelayed(tick, VERIFY_MS)
            }
            attempts > 8 -> finish(failure)
            else -> handler.postDelayed(tick, VERIFY_MS)
        }
    }

    /**
     * Pulsa el icono. One UI no atiende la acción estándar de clic en los iconos
     * del panel rápido (devuelve false), así que se usa un toque en el centro del icono.
     */
    private fun click(node: AccessibilityNodeInfo): Boolean {
        if (node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
            Log.d(TAG, "Clicked with ACTION_CLICK")
            return true
        }
        val bounds = Rect()
        node.getBoundsInScreen(bounds)
        if (bounds.isEmpty) {
            Log.d(TAG, "ACTION_CLICK failed and the tile has no bounds")
            return false
        }
        val path = Path().apply { moveTo(bounds.exactCenterX(), bounds.exactCenterY()) }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 60))
            .build()
        val dispatched = service.dispatchGesture(gesture, null, null)
        Log.d(TAG, "ACTION_CLICK failed; tap at ${bounds.centerX()},${bounds.centerY()} dispatched=$dispatched")
        return dispatched
    }

    /** Diagnóstico: qué ventanas ve el servicio y qué textos tiene el panel */
    private fun logWindows() {
        try {
            val windows = service.windows
            Log.d(TAG, "Windows seen: ${windows.size}")
            for (w in windows) {
                val root = w.root
                Log.d(
                    TAG,
                    "  window id=${w.id} type=${w.type} layer=${w.layer} " +
                        "pkg=${root?.packageName} children=${root?.childCount} title=${w.title}"
                )
                if (root?.packageName?.toString() == SYSTEM_UI) {
                    val labels = mutableListOf<String>()
                    collectLabels(root, labels)
                    Log.d(TAG, "  systemui labels (${labels.size}): ${labels.take(40)}")
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not log windows", e)
        }
    }

    private fun collectLabels(node: AccessibilityNodeInfo, out: MutableList<String>) {
        val label = listOfNotNull(node.text, node.contentDescription).joinToString(" ") { it.toString() }
        if (label.isNotBlank()) out.add(label)
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            collectLabels(child, out)
        }
    }

    private fun findTile(): AccessibilityNodeInfo? {
        val roots = service.windows.mapNotNull { it.root }
            .filter { it.packageName?.toString() == SYSTEM_UI }
        for (root in roots) {
            val node = search(root) ?: continue
            return clickableAncestor(node)
        }
        return null
    }

    private fun search(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val label = listOfNotNull(node.text, node.contentDescription)
            .joinToString(" ") { it.toString() }
            .lowercase()
        if (label.length <= 80 && TILE_LABELS.any { label.contains(it) }) return node
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            search(child)?.let { return it }
        }
        return null
    }

    private fun clickableAncestor(node: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        var current: AccessibilityNodeInfo? = node
        var depth = 0
        while (current != null && depth < 5) {
            if (current.isClickable) return current
            current = current.parent
            depth++
        }
        return null
    }

    private fun swipeToNextPage() {
        val metrics = service.resources.displayMetrics
        val y = metrics.heightPixels * 0.30f
        val path = Path().apply {
            moveTo(metrics.widthPixels * 0.85f, y)
            lineTo(metrics.widthPixels * 0.15f, y)
        }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, 250))
            .build()
        service.dispatchGesture(gesture, null, null)
        Log.d(TAG, "Swiping the quick panel to the next page")
    }

    private fun finish(code: String) {
        if (!running) return
        running = false
        handler.removeCallbacks(tick)
        handler.removeCallbacks(timeout)
        Log.d(TAG, "Finished: $code")
        closePanel()
        // Dar un momento a que el panel se cierre antes de avisar
        val done = callback
        callback = null
        handler.postDelayed({ done?.invoke(code) }, 600)
    }

    private fun closePanel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_DISMISS_NOTIFICATION_SHADE)
        } else {
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
        }
    }
}
