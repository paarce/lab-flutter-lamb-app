package com.accessibilityapp.lamb

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Path
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Lee de WhatsApp qué chats tienen mensajes sin leer (Funcionalidad 14).
 *
 * WhatsApp no tiene API para cuentas personales, así que se hace como lo haría
 * una persona: abre WhatsApp, pulsa el filtro "No leídos" de la lista de chats,
 * lee cada fila y vuelve a lamb.
 *
 * Privacidad: solo actúa cuando **el usuario lo pide** (voz o botón). De cada
 * fila solo toma **el nombre, la hora y el número de mensajes**; no lee, guarda
 * ni envía el texto de los mensajes. El registro (logcat) solo lleva la
 * estructura de la pantalla con los textos tapados ([mask]), nunca nombres.
 *
 * **Frágil por naturaleza:** depende de la pantalla de WhatsApp. Se reconocen
 * las filas por id (`conversations_row_*`) y, si no, por la forma; si WhatsApp
 * cambia, el resultado es un código de error claro, no un dato inventado.
 *
 * Resultado (código de texto, lo recibe Flutter):
 * - `ok`              leyó la lista (puede venir vacía)
 * - `not_installed`   no hay WhatsApp
 * - `not_registered`  WhatsApp está sin configurar (pantalla de registro)
 * - `locked`          el teléfono está bloqueado
 * - `filter_not_found` no encontró el filtro "No leídos" (otro idioma o versión)
 * - `list_not_found`  no llegó a la lista de chats
 * - `timeout`         tardó demasiado
 * - `busy`            ya había una lectura en marcha
 */
class WhatsAppUnreadReader(private val service: AccessibilityService) {

    /** Una fila: lo único que sale de WhatsApp. */
    data class Row(val name: String, val whenText: String, val count: Int)

    private companion object {
        const val TAG = "WhatsAppUnread"
        const val WHATSAPP = "com.whatsapp"

        /** Texto del filtro en distintos idiomas, en minúsculas */
        val FILTER_LABELS = listOf(
            "no leídos", "no leidos", "unread", "não lidos", "não lidas", "nao lidos",
            "non lus", "non lette", "ungelesen",
        )

        /** Texto del filtro "Todos" en distintos idiomas */
        val ALL_LABELS = listOf("filtro todos", "todos", "filter all", " all,", "tudo", "tous", "tutti", "alle")

        /** Pestañas de abajo: sirven para saber que estamos en la pantalla principal */
        val TAB_LABELS = listOf(
            "chats", "novedades", "updates", "llamadas", "calls", "comunidades",
            "communities", "estados", "status",
        )

        /** Frases de la pantalla de registro */
        val REGISTRATION_HINTS = listOf(
            "aceptar y continuar", "agree and continue", "bienvenido a whatsapp",
            "welcome to whatsapp", "aceitar e continuar",
        )

        /** Textos que no son datos privados: se pueden mostrar sin tapar en el diagnóstico */
        val PUBLIC_LABELS = FILTER_LABELS + TAB_LABELS + listOf(
            "todos", "all", "favoritos", "favorites", "grupos", "groups", "ayer", "yesterday",
            "lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo",
            "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        ) + REGISTRATION_HINTS

        val TIME_LIKE = Regex("""^\d{1,2}[:.]\d{2}(\s?[ap]\.?\s?m\.?)?$""", RegexOption.IGNORE_CASE)
        val DATE_LIKE = Regex("""^\d{1,2}[/.\-]\d{1,2}[/.\-]\d{2,4}$""")
        val DIGITS = Regex("""^\d{1,4}$""")
        val COUNT_IN_DESCRIPTION = Regex("""(\d+)\s+(mensajes?|messages?|mensagens?)""", RegexOption.IGNORE_CASE)

        const val LAUNCH_POLL_MS = 500L
        const val POLL_MS = 500L
        const val FILTER_SETTLE_MS = 1_800L
        const val EMPTY_RETRIES = 4

        /** Restaurar el filtro "Todos": intentos (cada POLL_MS) y cuándo volver a abrir WhatsApp */
        const val RESTORE_MAX_ATTEMPTS = 30
        const val RESTORE_RELAUNCH_EVERY = 5
        const val RESTORE_MAX_BACKS = 4

        const val PREFS = "lamb_whatsapp"
        const val KEY_FILTER_DIRTY = "filter_dirty"
        const val SCROLL_SETTLE_MS = 700L
        const val CLEANUP_SETTLE_MS = 600L
        const val RETURN_SETTLE_MS = 800L
        const val MAX_LAUNCH_ATTEMPTS = 24
        const val MAX_FILTER_ATTEMPTS = 24
        const val MAX_SCROLLS = 3
        const val MAX_ROWS = 12
        const val TOTAL_TIMEOUT_MS = 45_000L
    }

    private enum class Phase { WAIT_APP, FIND_FILTER, READ, RESTORE }

    /** Qué hace esta ejecución: leer los no leídos, o solo dejar WhatsApp en "Todos" */
    private enum class Mode { READ_UNREAD, SHOW_ALL }

    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var callback: ((String, List<Row>, Boolean) -> Unit)? = null
    private var mode = Mode.READ_UNREAD

    /** Resultado a devolver cuando termine la restauración del filtro */
    private var pendingCode = "ok"
    private var restoreAttempts = 0
    private var restoreBacks = 0

    /** Esta ejecución llegó a tocar los filtros de WhatsApp */
    private var touchedFilter = false

    private var phase = Phase.WAIT_APP
    private var attempts = 0
    private var scrolls = 0

    /** Las filas se juntan entre desplazamientos, sin repetir */
    private val rows = LinkedHashMap<String, Row>()

    private val tick = Runnable { onTick() }
    private val timeout = Runnable { endRun("timeout") }

    private val prefs get() = service.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /**
     * ¿Quedó WhatsApp con un filtro que no es "Todos" la última vez? Se anota **antes** de tocar
     * un filtro y se borra solo cuando se comprueba que "Todos" quedó elegido, así que si la app o
     * el servicio mueren a mitad, la marca sigue ahí y se puede arreglar después.
     */
    fun isFilterDirty(): Boolean = prefs.getBoolean(KEY_FILTER_DIRTY, false)

    private fun setDirty(value: Boolean) {
        prefs.edit().putBoolean(KEY_FILTER_DIRTY, value).apply()
    }

    /** Lee los chats con mensajes sin leer y vuelve a lamb */
    fun run(onDone: (String, List<Row>, Boolean) -> Unit) = start(Mode.READ_UNREAD, onDone)

    /** Abre WhatsApp con todos los chats (filtro "Todos") y **se queda en WhatsApp** */
    fun showAllChats(onDone: (String, Boolean) -> Unit) =
        start(Mode.SHOW_ALL) { code, _, restored -> onDone(code, restored) }

    private fun start(newMode: Mode, onDone: (String, List<Row>, Boolean) -> Unit) {
        if (running) {
            onDone("busy", emptyList(), true)
            return
        }
        val keyguard = service.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (keyguard.isKeyguardLocked) {
            onDone("locked", emptyList(), true)
            return
        }
        val intent = service.packageManager.getLaunchIntentForPackage(WHATSAPP)
        if (intent == null) {
            onDone("not_installed", emptyList(), true)
            return
        }

        running = true
        mode = newMode
        callback = onDone
        phase = Phase.WAIT_APP
        attempts = 0
        scrolls = 0
        touchedFilter = false
        pendingCode = "ok"
        restoreAttempts = 0
        restoreBacks = 0
        rows.clear()

        // CLEAR_TOP: si WhatsApp estaba dentro de un chat, vuelve a la lista
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        try {
            service.startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Could not launch WhatsApp", e)
            finish("timeout", restored = true)
            return
        }
        handler.postDelayed(timeout, TOTAL_TIMEOUT_MS)
        handler.postDelayed(tick, LAUNCH_POLL_MS)
    }

    private fun onTick() {
        if (!running) return
        try {
            when (phase) {
                Phase.WAIT_APP -> waitForApp()
                Phase.FIND_FILTER -> findFilter()
                Phase.READ -> readList()
                Phase.RESTORE -> restoreAll()
            }
        } catch (e: Exception) {
            Log.w(TAG, "Reading failed", e)
            endRun("list_not_found")
        }
    }

    private fun waitForApp() {
        val root = whatsAppRoot()
        if (root == null) {
            attempts++
            if (attempts > MAX_LAUNCH_ATTEMPTS) finish("timeout", restored = true) else handler.postDelayed(tick, LAUNCH_POLL_MS)
            return
        }
        if (isRegistration(root)) {
            Log.d(TAG, "WhatsApp shows the registration screen")
            logTree(root)
            finish("not_registered", restored = true)
            return
        }
        if (mode == Mode.SHOW_ALL) {
            endRun("ok")
            return
        }
        phase = Phase.FIND_FILTER
        attempts = 0
        handler.postDelayed(tick, POLL_MS)
    }

    private fun findFilter() {
        val root = whatsAppRoot()
        val chip = root?.let { findChip(it) }
        if (chip != null) {
            // Se anota ANTES de tocar nada: pase lo que pase después, hay que dejar "Todos"
            touchedFilter = true
            setDirty(true)
            if (isChipSelected(chip)) {
                Log.d(TAG, "Filter was already selected")
            } else if (click(chip)) {
                Log.d(TAG, "Filter clicked")
            } else {
                Log.d(TAG, "Filter found but could not be clicked")
            }
            phase = Phase.READ
            attempts = 0
            handler.postDelayed(tick, FILTER_SETTLE_MS)
            return
        }

        attempts++
        val listPresent = root != null && looksLikeChatList(root)
        // Los filtros aparecen cuando la lista de chats ya cargó (puede tardar unos segundos
        // tras abrir WhatsApp). Con chats a la vista y sin filtro, no insistir: versión
        // antigua u otro idioma. Sin chats aún, esperar más.
        val rowsVisible = root != null && hasChatRows(root)
        if (listPresent && ((rowsVisible && attempts >= 6) || attempts >= 20)) {
            root?.let { logTree(it) }
            endRun("filter_not_found")
            return
        }
        // Dentro de un chat o de otra pantalla: atrás (máximo 3 veces)
        if (!listPresent && (attempts == 4 || attempts == 8 || attempts == 12)) {
            Log.d(TAG, "Not on the chat list, going back")
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
        }
        if (attempts > MAX_FILTER_ATTEMPTS) {
            root?.let { logTree(it) }
            endRun(if (listPresent) "filter_not_found" else "list_not_found")
            return
        }
        handler.postDelayed(tick, POLL_MS)
    }

    private fun readList() {
        val root = whatsAppRoot()
        if (root == null) {
            // WhatsApp dejó de estar delante (otra app, una llamada...): restaurar igualmente
            endRun("list_not_found")
            return
        }
        if (scrolls == 0) logTree(root)

        // Las filas se leen por su identificador: la lista no siempre se puede desplazar (con
        // pocos chats cabe entera) y no sirve buscarla como "lo desplazable más grande"
        val before = rows.size
        collectRows(root)
        Log.d(TAG, "Read pass ${scrolls + 1}: ${rows.size} rows (+${rows.size - before})")

        val list = findScrollableList(root)
        val canScroll = list != null && scrolls < MAX_SCROLLS && rows.size < MAX_ROWS
        if (canScroll && (rows.size > before || scrolls == 0) &&
            list!!.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)
        ) {
            scrolls++
            handler.postDelayed(tick, SCROLL_SETTLE_MS)
            return
        }

        // Sin filas: la lista puede estar repintándose tras pulsar el filtro. Se reintenta
        // unas veces antes de dar por hecho que no hay mensajes sin leer
        if (rows.isEmpty() && scrolls == 0 && attempts < EMPTY_RETRIES) {
            attempts++
            handler.postDelayed(tick, SCROLL_SETTLE_MS)
            return
        }
        // Sin filas y sin lista: o no hay mensajes sin leer (la pantalla principal
        // sigue ahí) o no se llegó a la lista
        endRun(if (rows.isEmpty() && !looksLikeChatList(root) && findChip(root) == null) "list_not_found" else "ok")
    }

    /**
     * **Toda salida pasa por aquí** (éxito, error, tiempo agotado, WhatsApp que se va): antes de
     * devolver nada se deja WhatsApp en "Todos" y se comprueba. Es una regla de producto: el
     * usuario no ve la pantalla y no puede arreglar un filtro olvidado.
     */
    private fun endRun(code: String) {
        if (!running || phase == Phase.RESTORE) return
        handler.removeCallbacks(timeout)
        pendingCode = code
        phase = Phase.RESTORE
        restoreAttempts = 0
        restoreBacks = 0
        Log.d(TAG, "Ending ($code): restoring the \"Todos\" filter")
        handler.postDelayed(tick, 100)
    }

    /**
     * Deja el filtro "Todos" elegido y lo comprueba. Los filtros son botones de opción: pulsar otra
     * vez "No leídos" no lo quita, hay que elegir "Todos". Si no se ve la fila de filtros (la lista
     * se desplazó, se abrió un chat, WhatsApp no está delante) se vuelve a ella.
     */
    private fun restoreAll() {
        restoreAttempts++
        if (restoreAttempts > RESTORE_MAX_ATTEMPTS) {
            // Solo es un fallo si se tocó un filtro (o ya había quedado uno mal de antes)
            val failed = touchedFilter || isFilterDirty()
            Log.w(TAG, "Could not restore the filter after $RESTORE_MAX_ATTEMPTS attempts (needed=$failed)")
            finish(pendingCode, restored = !failed)
            return
        }

        val root = whatsAppRoot()
        if (root == null) {
            // WhatsApp no está delante: volver a abrirlo (de vez en cuando, sin atosigar)
            if (restoreAttempts % RESTORE_RELAUNCH_EVERY == 1) relaunchWhatsApp()
            handler.postDelayed(tick, POLL_MS)
            return
        }
        if (isRegistration(root)) {
            finish(pendingCode, restored = true)  // sin configurar: no hay filtros
            return
        }

        // Los filtros están en la pestaña Chats: si WhatsApp está en otra (Novedades, Llamadas...), ir a ella
        val chatsTab = findChatsTab(root)
        if (chatsTab != null && !chatsTab.isSelected) {
            Log.d(TAG, "Restore attempt $restoreAttempts: going to the Chats tab")
            click(chatsTab)
            handler.postDelayed(tick, CLEANUP_SETTLE_MS)
            return
        }

        val all = findAllChip(root)
        if (all != null) {
            if (isChipSelected(all)) {
                Log.d(TAG, "Filter \"Todos\" verified after $restoreAttempts attempt(s)")
                setDirty(false)
                finish(pendingCode, restored = true)
                return
            }
            Log.d(TAG, "Restore attempt $restoreAttempts: choosing \"Todos\"")
            click(all)
            handler.postDelayed(tick, CLEANUP_SETTLE_MS)
            return
        }

        // No se ven los filtros
        if (looksLikeChatList(root)) {
            // En la lista pero sin la fila de filtros: está más abajo del principio. Subir.
            val list = findScrollableList(root)
            if (list != null && list.performAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD)) {
                handler.postDelayed(tick, SCROLL_SETTLE_MS)
                return
            }
            // Arriba del todo y sin filtros: WhatsApp aún no los pinta, o no los tiene (sin chats).
            // Si no se tocó ningún filtro no hay nada que restaurar.
            if (!touchedFilter && !isFilterDirty() && restoreAttempts >= 4) {
                finish(pendingCode, restored = true)
                return
            }
        } else if (restoreBacks < RESTORE_MAX_BACKS) {
            // Dentro de un chat u otra pantalla de WhatsApp: atrás
            restoreBacks++
            Log.d(TAG, "Not on the chat list, going back ($restoreBacks/$RESTORE_MAX_BACKS)")
            service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
            handler.postDelayed(tick, SCROLL_SETTLE_MS)
            return
        }
        handler.postDelayed(tick, POLL_MS)
    }

    /** La pestaña "Chats" de la barra de abajo (su texto empieza por "Chats", a veces con el número de no leídos) */
    private fun findChatsTab(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        val bottom = service.resources.displayMetrics.heightPixels * 0.75
        var found: AccessibilityNodeInfo? = null
        walk(root) { node ->
            if (found != null) return@walk
            val text = label(node).lowercase()
            if (text.startsWith("chats") || text == "chats") {
                val r = Rect()
                node.getBoundsInScreen(r)
                if (r.top > bottom && r.width() > 0) found = node
            }
        }
        return found
    }

    private fun relaunchWhatsApp() {
        val intent = service.packageManager.getLaunchIntentForPackage(WHATSAPP) ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        try {
            Log.d(TAG, "WhatsApp is not in front: opening it again to restore the filter")
            service.startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Could not reopen WhatsApp", e)
        }
    }

    /**
     * ¿Está elegido este filtro? La descripción dice "Filtro Todos, , Seleccionado" o "..., No
     * seleccionado". `isChecked` no es fiable en estos botones, así que primero se mira el texto.
     */
    private fun isChipSelected(node: AccessibilityNodeInfo): Boolean {
        val state = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            node.stateDescription?.toString() ?: ""
        } else ""
        val text = (label(node) + " " + state).lowercase()
        val negative = listOf(
            "no seleccionad", "not selected", "não selecionad", "nao selecionad",
            "non sélectionn", "non selezionat", "nicht ausgewählt",
        )
        val positive = listOf("seleccionad", "selected", "selecionad", "sélectionn", "selezionat", "ausgewählt")
        return when {
            negative.any { text.contains(it) } -> false
            positive.any { text.contains(it) } -> true
            else -> node.isChecked || node.isSelected
        }
    }

    // ========================================
    // Leer la pantalla
    // ========================================

    private fun whatsAppRoot(): AccessibilityNodeInfo? {
        val fromWindows = service.windows.mapNotNull { it.root }
            .firstOrNull { it.packageName?.toString() == WHATSAPP }
        if (fromWindows != null) return fromWindows
        val active = service.rootInActiveWindow
        return if (active?.packageName?.toString() == WHATSAPP) active else null
    }

    private fun label(node: AccessibilityNodeInfo): String =
        (node.text ?: node.contentDescription)?.toString()?.trim() ?: ""

    private fun isRegistration(root: AccessibilityNodeInfo): Boolean {
        var found = false
        walk(root) { node ->
            val text = label(node).lowercase()
            if (text.isNotEmpty() && REGISTRATION_HINTS.any { text.contains(it) }) found = true
        }
        return found
    }

    private fun hasChatRows(root: AccessibilityNodeInfo): Boolean {
        var found = false
        walk(root) { node ->
            if (node.viewIdResourceName?.endsWith("conversations_row_contact_name") == true) found = true
        }
        return found
    }

    private fun looksLikeChatList(root: AccessibilityNodeInfo): Boolean {
        var tabs = 0
        var rowIds = false
        walk(root) { node ->
            if (node.viewIdResourceName?.contains("conversations_row") == true) rowIds = true
            val text = label(node).lowercase()
            if (text.isNotEmpty() && TAB_LABELS.contains(text)) tabs++
        }
        return rowIds || tabs >= 2
    }

    /** El filtro "Todos" (el de por defecto), para dejar la lista como estaba */
    private fun findAllChip(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        var found: AccessibilityNodeInfo? = null
        walk(root) { node ->
            if (found != null) return@walk
            val text = label(node).lowercase()
            val cls = node.className?.toString() ?: ""
            val byId = node.viewIdResourceName?.endsWith("_all") == true
            val byText = cls.contains("RadioButton") && ALL_LABELS.any { text.contains(it) }
            if (byId || byText) found = node
        }
        return found
    }

    /**
     * El filtro "No leídos": en WhatsApp es un botón de opción (RadioButton) cuya descripción es
     * larga ("Filtro No leídos, , No marcado"), así que se busca que la **contenga**. Solo se
     * miran botones de opción, para no confundirlo con un chat que se llame igual.
     */
    private fun findChip(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        var found: AccessibilityNodeInfo? = null
        walk(root) { node ->
            if (found != null) return@walk
            val text = label(node).lowercase()
            val cls = node.className?.toString() ?: ""
            val isOption = cls.contains("RadioButton") || cls.contains("Chip") ||
                node.viewIdResourceName?.contains("filter") == true
            if (FILTER_LABELS.contains(text) || (isOption && FILTER_LABELS.any { text.contains(it) })) found = node
        }
        val chip = found ?: return null
        var current: AccessibilityNodeInfo? = chip
        var depth = 0
        while (current != null && depth < 4) {
            if (current.isClickable) return current
            current = current.parent
            depth++
        }
        return chip
    }

    /**
     * Las filas de chat visibles: cada una es un botón `contact_row_container`. Se descartan las
     * de la pestaña de al lado (Novedades), que existen pero están fuera de la pantalla (ancho 0).
     */
    private fun collectRows(root: AccessibilityNodeInfo) {
        walk(root) { node ->
            if (node.viewIdResourceName?.endsWith("contact_row_container") == true) {
                val r = Rect()
                node.getBoundsInScreen(r)
                if (r.width() > 0 && r.height() > 0) {
                    describeRow(node)?.let { rows.putIfAbsent("${it.name}|${it.whenText}", it) }
                }
            }
        }
    }

    /** La lista de chats, solo para desplazarla: es la que tiene el id `list` y se puede desplazar */
    private fun findScrollableList(root: AccessibilityNodeInfo): AccessibilityNodeInfo? {
        var best: AccessibilityNodeInfo? = null
        walk(root) { node ->
            if (best == null && node.isScrollable && node.viewIdResourceName?.endsWith(":id/list") == true) best = node
        }
        return best
    }

    /**
     * Saca de una fila el nombre, la hora y el número de mensajes. El texto del
     * último mensaje se ignora: ni se guarda ni sale de aquí.
     */
    private fun describeRow(row: AccessibilityNodeInfo): Row? {
        class Entry(val id: String, val text: String)
        val entries = mutableListOf<Entry>()
        walk(row) { node ->
            val text = label(node)
            if (text.isNotEmpty()) entries.add(Entry(node.viewIdResourceName ?: "", text))
        }
        if (entries.isEmpty()) return null

        fun byId(vararg suffixes: String) =
            entries.firstOrNull { e -> suffixes.any { e.id.endsWith(it) } }?.text

        val whenText = byId("conversations_row_date", "row_date", "_date")
            ?: entries.map { it.text }.firstOrNull { isTimeLike(it) }
            ?: ""

        val countText = byId("conversations_row_message_count", "message_count", "unread_count")
            ?: entries.map { it.text }.firstOrNull { it != whenText && DIGITS.matches(it) }
            ?: entries.map { it.text }.firstOrNull { COUNT_IN_DESCRIPTION.containsMatchIn(it) }
        // El texto de la insignia es "1 mensaje no leído", con un carácter invisible delante
        val count = countText?.let { Regex("""\d+""").find(it)?.value?.toIntOrNull() }
            ?: row.contentDescription?.toString()?.let { COUNT_IN_DESCRIPTION.find(it)?.groupValues?.get(1)?.toIntOrNull() }
            ?: 0

        val name = byId("conversations_row_contact_name", "contact_name")
            ?: entries.map { it.text }.firstOrNull { it != whenText && it != countText && !DIGITS.matches(it) && !isTimeLike(it) }
            ?: return null
        if (name.isBlank()) return null
        // Sin fecha no es un chat (cabeceras como "Archivados")
        if (whenText.isBlank()) return null
        return Row(name = name, whenText = whenText, count = count)
    }

    private fun isTimeLike(text: String): Boolean {
        val t = text.trim()
        if (TIME_LIKE.matches(t) || DATE_LIKE.matches(t)) return true
        return PUBLIC_LABELS.contains(t.lowercase()) && !FILTER_LABELS.contains(t.lowercase()) &&
            !TAB_LABELS.contains(t.lowercase())
    }

    private inline fun walk(node: AccessibilityNodeInfo, action: (AccessibilityNodeInfo) -> Unit) {
        val stack = ArrayDeque<AccessibilityNodeInfo>()
        stack.addLast(node)
        var visited = 0
        while (stack.isNotEmpty() && visited < 2_000) {
            val current = stack.removeLast()
            visited++
            action(current)
            for (i in current.childCount - 1 downTo 0) {
                current.getChild(i)?.let { stack.addLast(it) }
            }
        }
    }

    // ========================================
    // Acciones
    // ========================================

    /** Como en MobileDataResetter: One UI a veces ignora ACTION_CLICK, y se toca en el centro */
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

    private fun returnToApp() {
        val intent = service.packageManager.getLaunchIntentForPackage(service.packageName) ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
        try {
            service.startActivity(intent)
        } catch (e: Exception) {
            Log.w(TAG, "Could not return to the app", e)
        }
    }

    private fun finish(code: String, restored: Boolean) {
        if (!running) return
        running = false
        handler.removeCallbacks(tick)
        handler.removeCallbacks(timeout)
        Log.d(TAG, "Finished: $code (${rows.size} rows, filter restored=$restored)")
        val result = rows.values.toList()
        val done = callback
        callback = null
        // "Abrir WhatsApp todos" se queda en WhatsApp; la lectura vuelve a lamb
        if (mode == Mode.READ_UNREAD) returnToApp()
        // Dar un momento a que lamb vuelva a estar delante antes de avisar
        handler.postDelayed({ done?.invoke(code, result, restored) }, RETURN_SETTLE_MS)
    }

    // ========================================
    // Diagnóstico (sin datos privados)
    // ========================================

    /**
     * Estructura de la pantalla de WhatsApp con los textos tapados: letras → a,
     * cifras → 9 (la forma de una hora o un nombre se ve, pero no quién es).
     * Solo se dejan tal cual las etiquetas de la propia interfaz ([PUBLIC_LABELS]).
     * Se ve con `adb logcat -s WhatsAppUnread`.
     */
    private fun logTree(root: AccessibilityNodeInfo) {
        try {
            val sb = StringBuilder("WhatsApp screen (texts masked):\n")
            fun dump(node: AccessibilityNodeInfo, depth: Int) {
                if (depth > 40) return
                val r = Rect()
                node.getBoundsInScreen(r)
                val text = label(node)
                val id = node.viewIdResourceName?.substringAfter(":id/") ?: ""
                val interesting = text.isNotEmpty() || node.isClickable || node.isScrollable ||
                    id.contains("conversations") || id == "list" || id == "pager"
                if (!interesting) {
                    for (i in 0 until node.childCount) node.getChild(i)?.let { dump(it, depth + 1) }
                    return
                }
                sb.append("d$depth ")
                    .append(node.className?.toString()?.substringAfterLast('.'))
                    .append(" id=").append(node.viewIdResourceName?.substringAfter(":id/") ?: "-")
                    .append(" text=").append(mask(text))
                    .append(if (node.isClickable) " click" else "")
                    .append(if (node.isScrollable) " scroll" else "")
                    .append(if (node.isSelected) " sel" else "")
                    .append(" [").append(r.left).append(',').append(r.top).append(',')
                    .append(r.right).append(',').append(r.bottom).append("]\n")
                for (i in 0 until node.childCount) node.getChild(i)?.let { dump(it, depth + 1) }
            }
            dump(root, 0)
            // logcat corta las líneas largas: se manda por trozos
            sb.toString().chunked(3_500).forEach { Log.d(TAG, it) }
        } catch (e: Exception) {
            Log.w(TAG, "Could not log the tree", e)
        }
    }

    private fun mask(text: String): String {
        if (text.isEmpty()) return "\"\""
        if (PUBLIC_LABELS.contains(text.lowercase())) return "\"$text\""
        val shape = text.map { c ->
            when {
                c.isLetter() -> 'a'
                c.isDigit() -> '9'
                else -> c
            }
        }.joinToString("")
        return "\"${shape.take(40)}\"(${text.length})"
    }
}
