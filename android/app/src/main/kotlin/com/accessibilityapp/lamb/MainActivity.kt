package com.accessibilityapp.lamb

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.app.role.RoleManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.os.BatteryManager
import android.provider.Settings
import android.util.DisplayMetrics
import android.util.Log
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.*

/**
 * MainActivity for Flutter app
 *
 * Handles Platform Channel communication for:
 * - Starting/stopping foreground service for MediaProjection (Android 14+ requirement)
 *
 * Screen capture is handled by flutter_webrtc plugin, but it requires the foreground
 * service to be running first.
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "MainActivity"
        private const val CHANNEL = "com.accessibilityapp/foreground_service"
        private const val WHATSAPP_CHANNEL = "com.accessibilityapp/whatsapp"
        private const val SYSTEM_INFO_CHANNEL = "com.accessibilityapp/system_info"
        private const val PHONE_STATUS_CHANNEL = "com.accessibilityapp/phone_status"
        private const val NETWORK_CHANNEL = "com.accessibilityapp/network"
        private const val APP_UPDATE_CHANNEL = "com.accessibilityapp/app_update"
        private const val WHATSAPP_UNREAD_CHANNEL = "com.accessibilityapp/whatsapp_unread"
        private const val ASSISTANT_CHANNEL = "com.accessibilityapp/assistant"
        private const val WHATSAPP_PACKAGE = "com.whatsapp"
    }

    private var assistantChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleAssistIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleAssistIntent(intent)
    }

    override fun onDestroy() {
        AssistantBridge.onRequest = null
        super.onDestroy()
    }

    /** El asistente (o un "asistir" directo) abrió la app: lamb debe ponerse a escuchar */
    private fun handleAssistIntent(intent: Intent?) {
        if (!AssistantBridge.isAssistIntent(intent)) return
        Log.d(TAG, "Opened by the assistant: asking Flutter to listen")
        intent?.removeExtra(AssistantBridge.EXTRA_LISTEN)
        AssistantBridge.request()
    }

    override fun onPause() {
        super.onPause()
        AppUpdater.markLeftApp()
    }

    override fun onResume() {
        super.onResume()
        AppUpdater.resumeSignInIfNeeded(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Setup MethodChannel for foreground service control
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startForegroundService" -> {
                    try {
                        Log.d(TAG, "Starting foreground service for screen capture")
                        // El usuario acaba de pedir compartir pantalla: el servicio
                        // de accesibilidad acepta el diálogo de captura que viene ahora
                        AssistantAccessibilityService.armCaptureAutoAccept()
                        ScreenCaptureService.start(this)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to start foreground service", e)
                        result.error(
                            "SERVICE_START_FAILED",
                            "Failed to start foreground service: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "stopForegroundService" -> {
                    try {
                        Log.d(TAG, "Stopping foreground service")
                        AssistantAccessibilityService.disarmCaptureAutoAccept()
                        ScreenCaptureService.stop(this)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to stop foreground service", e)
                        result.error(
                            "SERVICE_STOP_FAILED",
                            "Failed to stop foreground service: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "getScreenDimensions" -> {
                    try {
                        Log.d(TAG, "Getting screen dimensions")
                        val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
                        val display = windowManager.defaultDisplay
                        val metrics = DisplayMetrics()
                        display.getRealMetrics(metrics)

                        val dimensions = mapOf(
                            "width" to metrics.widthPixels,
                            "height" to metrics.heightPixels
                        )

                        Log.d(TAG, "Screen dimensions: ${metrics.widthPixels}x${metrics.heightPixels}")
                        result.success(dimensions)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to get screen dimensions", e)
                        result.error(
                            "SCREEN_DIMENSIONS_FAILED",
                            "Failed to get screen dimensions: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "simulateTap" -> {
                    try {
                        val x = call.argument<Double>("x")
                        val y = call.argument<Double>("y")

                        if (x == null || y == null) {
                            result.error(
                                "INVALID_ARGUMENT",
                                "Missing x or y coordinates",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        Log.d(TAG, "Simulate tap requested at: ($x, $y)")

                        // Get AccessibilityService instance
                        val service = AssistantAccessibilityService.getInstance()
                        if (service == null) {
                            Log.e(TAG, "AccessibilityService not enabled")
                            result.error(
                                "PERMISSION_DENIED",
                                "Accessibility service is not enabled. Please enable it in Settings.",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        // Dispatch tap gesture
                        val success = service.simulateTap(x.toFloat(), y.toFloat())

                        if (success) {
                            Log.d(TAG, "Tap dispatched successfully")
                            result.success(null)
                        } else {
                            result.error("TAP_SIMULATION_FAILED", "Failed to dispatch tap", null)
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to simulate tap", e)
                        result.error(
                            "TAP_SIMULATION_FAILED",
                            "Failed to simulate tap: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "simulateLongPress", "simulateSwipe", "performRemoteButton", "typeRemoteText", "pressRemoteEnter" -> {
                    val service = AssistantAccessibilityService.getInstance()
                    if (service == null) {
                        result.error(
                            "PERMISSION_DENIED",
                            "Accessibility service is not enabled. Please enable it in Settings.",
                            null
                        )
                        return@setMethodCallHandler
                    }
                    try {
                        val ok = when (call.method) {
                            "simulateLongPress" -> service.simulateLongPress(
                                call.argument<Double>("x")!!.toFloat(),
                                call.argument<Double>("y")!!.toFloat()
                            )
                            "simulateSwipe" -> service.simulateSwipe(
                                call.argument<Double>("x1")!!.toFloat(),
                                call.argument<Double>("y1")!!.toFloat(),
                                call.argument<Double>("x2")!!.toFloat(),
                                call.argument<Double>("y2")!!.toFloat(),
                                (call.argument<Int>("durationMs") ?: 300).toLong()
                            )
                            "typeRemoteText" -> service.typeText(
                                call.argument<String>("text") ?: "",
                                call.argument<Boolean>("replace") ?: false
                            )
                            "pressRemoteEnter" -> service.pressEnter()
                            else -> service.performRemoteButton(call.argument<String>("name") ?: "")
                        }
                        if (ok) result.success(null)
                        else result.error("REMOTE_ACTION_FAILED", "${call.method} was not performed", null)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed ${call.method}", e)
                        result.error("REMOTE_ACTION_FAILED", "${call.method} failed: ${e.message}", null)
                    }
                }

                "openAccessibilitySettings" -> {
                    try {
                        Log.d(TAG, "Opening accessibility settings")
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to open accessibility settings", e)
                        result.error(
                            "SETTINGS_OPEN_FAILED",
                            "Failed to open accessibility settings: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }

        // Asistente digital: Flutter recoge aquí la petición de "escuchar" y el puente le avisa
        // cuando llega con la app ya abierta
        assistantChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ASSISTANT_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeListenRequest" -> result.success(AssistantBridge.consume())
                    else -> result.notImplemented()
                }
            }
        }
        AssistantBridge.onRequest = {
            runOnUiThread { assistantChannel?.invokeMethod("listenRequested", null) }
        }

        // MethodChannel para "Estado del teléfono": ajustes que no gestiona
        // permission_handler (servicio de accesibilidad y batería)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PHONE_STATUS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDefaultAssistant" -> result.success(isDefaultAssistant())
                "openAssistantSettings" -> result.success(openAssistantSettings())
                "isAccessibilityServiceEnabled" -> result.success(isAccessibilityServiceEnabled())
                "openAccessibilityServiceSettings" -> result.success(openAccessibilityServiceSettings())
                "isIgnoringBatteryOptimizations" -> {
                    val power = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(power.isIgnoringBatteryOptimizations(packageName))
                }
                "requestIgnoreBatteryOptimizations" -> result.success(requestIgnoreBatteryOptimizations())
                "openBatterySettings" -> result.success(
                    startSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                )
                else -> result.notImplemented()
            }
        }

        // MethodChannel para reiniciar los datos móviles (accesibilidad pulsa el
        // icono del panel rápido: Android no deja a una app tocar los datos)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NETWORK_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "resetMobileData" -> {
                    val service = AssistantAccessibilityService.getInstance()
                    if (service == null) {
                        result.success("service_off")
                    } else {
                        service.mobileDataResetter.run { code -> result.success(code) }
                    }
                }
                else -> result.notImplemented()
            }
        }

        // MethodChannel para buscar e instalar versiones nuevas (Firebase App Distribution)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            APP_UPDATE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "currentVersion" -> result.success(
                    mapOf(
                        "code" to AppUpdater.currentBuild(this),
                        "name" to AppUpdater.currentName(this),
                    )
                )
                "checkForUpdate" -> AppUpdater.check(this) { result.success(it) }
                "signIn" -> AppUpdater.signIn { result.success(it) }
                "installUpdate" -> AppUpdater.install(
                    this,
                    AssistantAccessibilityService.getInstance()
                ) { result.success(it) }
                "updateState" -> result.success(
                    mapOf(
                        "state" to AppUpdater.state,
                        "percent" to AppUpdater.percent,
                        "failure" to AppUpdater.failure,
                    )
                )
                "startedFromBuild" -> result.success(AppUpdater.startedFromBuild(this))
                "clearStartedFrom" -> {
                    AppUpdater.clearStartedFrom(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // MethodChannel para leer los chats de WhatsApp con mensajes sin leer
        // (accesibilidad pulsa el filtro "No leídos" y lee nombre, hora y número)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WHATSAPP_UNREAD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "readUnreadChats" -> {
                    val service = AssistantAccessibilityService.getInstance()
                    if (service == null) {
                        result.success(
                            mapOf("code" to "service_off", "chats" to emptyList<Map<String, Any>>(), "restored" to true)
                        )
                    } else {
                        service.whatsAppUnreadReader.run { code, rows, restored ->
                            result.success(
                                mapOf(
                                    "code" to code,
                                    "restored" to restored,
                                    "chats" to rows.map {
                                        mapOf("name" to it.name, "when" to it.whenText, "count" to it.count)
                                    },
                                )
                            )
                        }
                    }
                }
                // "Abrir WhatsApp todos": deja el filtro "Todos" y se queda en WhatsApp
                "showAllChats" -> {
                    val service = AssistantAccessibilityService.getInstance()
                    if (service == null) {
                        result.success(mapOf("code" to "service_off", "restored" to true))
                    } else {
                        service.whatsAppUnreadReader.showAllChats { code, restored ->
                            result.success(mapOf("code" to code, "restored" to restored))
                        }
                    }
                }
                // ¿Quedó WhatsApp con un filtro que no es "Todos" la última vez?
                "filterDirty" -> {
                    val service = AssistantAccessibilityService.getInstance()
                    result.success(service?.whatsAppUnreadReader?.isFilterDirty() ?: false)
                }
                else -> result.notImplemented()
            }
        }

        // Setup MethodChannel for WhatsApp automation
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WHATSAPP_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openWhatsApp" -> {
                    try {
                        Log.d(TAG, "Opening WhatsApp")
                        val intent = packageManager.getLaunchIntentForPackage(WHATSAPP_PACKAGE)

                        if (intent != null) {
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            Log.d(TAG, "WhatsApp opened successfully")
                            result.success(null)
                        } else {
                            Log.e(TAG, "WhatsApp not installed")
                            result.error(
                                "NOT_FOUND",
                                "WhatsApp is not installed on this device",
                                null
                            )
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to open WhatsApp", e)
                        result.error(
                            "WHATSAPP_OPEN_FAILED",
                            "Failed to open WhatsApp: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "isWhatsAppInstalled" -> {
                    try {
                        val intent = packageManager.getLaunchIntentForPackage(WHATSAPP_PACKAGE)
                        val isInstalled = intent != null
                        Log.d(TAG, "WhatsApp installed: $isInstalled")
                        result.success(isInstalled)
                    } catch (e: Exception) {
                        Log.e(TAG, "Error checking WhatsApp installation", e)
                        result.success(false)
                    }
                }

                "openChatByPhone" -> {
                    try {
                        val phone = call.argument<String>("phone")

                        if (phone.isNullOrBlank()) {
                            result.error(
                                "INVALID_PHONE",
                                "Phone number cannot be empty",
                                null
                            )
                            return@setMethodCallHandler
                        }

                        Log.d(TAG, "Opening WhatsApp chat for phone: $phone")

                        // Use wa.me deep link to open chat
                        // Con "text", el chat se abre con el mensaje ya escrito
                        val text = call.argument<String>("text")
                        val uri = android.net.Uri.parse(
                            if (text.isNullOrBlank()) "https://wa.me/$phone"
                            else "https://wa.me/$phone?text=" + android.net.Uri.encode(text)
                        )
                        val intent = Intent(Intent.ACTION_VIEW, uri)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        // Directo a WhatsApp: sin esto el enlace https podría abrirse
                        // en el navegador, y en Android 11+ resolveActivity no vería
                        // WhatsApp (visible gracias a <queries> del manifiesto)
                        intent.setPackage(WHATSAPP_PACKAGE)

                        // Check if WhatsApp can handle this intent
                        if (intent.resolveActivity(packageManager) != null) {
                            startActivity(intent)
                            Log.d(TAG, "WhatsApp chat opened successfully")
                            result.success(null)
                        } else {
                            // Fallback: try opening WhatsApp directly
                            val fallbackIntent = packageManager.getLaunchIntentForPackage(WHATSAPP_PACKAGE)
                            if (fallbackIntent != null) {
                                fallbackIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(fallbackIntent)
                                Log.d(TAG, "WhatsApp opened (fallback - no wa.me support)")
                                result.success(null)
                            } else {
                                Log.e(TAG, "WhatsApp not installed")
                                result.error(
                                    "NOT_FOUND",
                                    "WhatsApp is not installed on this device",
                                    null
                                )
                            }
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to open WhatsApp chat", e)
                        result.error(
                            "CHAT_OPEN_FAILED",
                            "Failed to open WhatsApp chat: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }

        // Setup MethodChannel for System Info
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SYSTEM_INFO_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getTime" -> {
                    try {
                        val time = getCurrentTimeFormatted()
                        Log.d(TAG, "Time: $time")
                        result.success(time)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to get time", e)
                        result.error(
                            "TIME_ERROR",
                            "Failed to get time: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "getDate" -> {
                    try {
                        val date = getCurrentDateFormatted()
                        Log.d(TAG, "Date: $date")
                        result.success(date)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to get date", e)
                        result.error(
                            "DATE_ERROR",
                            "Failed to get date: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                "getBatteryLevel" -> {
                    try {
                        val level = getBatteryLevelInternal()
                        Log.d(TAG, "Battery level: $level%")
                        result.success(level)
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed to get battery level", e)
                        result.error(
                            "BATTERY_ERROR",
                            "Failed to get battery level: ${e.message}",
                            e.stackTraceToString()
                        )
                    }
                }

                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    /**
     * Obtiene la hora actual en formato accesible para TTS
     *
     * Formato: "2:30 de la tarde" (no "14:30")
     */
    private fun getCurrentTimeFormatted(): String {
        val calendar = Calendar.getInstance()
        val hour = calendar.get(Calendar.HOUR_OF_DAY)
        val minute = calendar.get(Calendar.MINUTE)

        // Determinar período del día para formato accesible
        val period = when {
            hour < 12 -> "de la mañana"
            hour < 20 -> "de la tarde"
            else -> "de la noche"
        }

        // Convertir a formato 12 horas
        val hour12 = if (hour > 12) hour - 12 else if (hour == 0) 12 else hour

        // Formatear minutos con 2 dígitos
        val minuteStr = minute.toString().padStart(2, '0')

        return "$hour12:$minuteStr $period"
    }

    /**
     * Obtiene la fecha actual en formato accesible para TTS
     *
     * Formato: "25 de enero de 2026" (no "25/01/2026")
     */
    private fun getCurrentDateFormatted(): String {
        val calendar = Calendar.getInstance()
        val day = calendar.get(Calendar.DAY_OF_MONTH)
        val monthNames = arrayOf(
            "enero", "febrero", "marzo", "abril", "mayo", "junio",
            "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"
        )
        val month = monthNames[calendar.get(Calendar.MONTH)]
        val year = calendar.get(Calendar.YEAR)

        return "$day de $month de $year"
    }

    /**
     * Obtiene el nivel de batería actual
     *
     * Returns porcentaje de 0 a 100
     */
    private fun getBatteryLevelInternal(): Int {
        val batteryManager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        return batteryManager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
    }

    // ---- Estado del teléfono ----

    private fun accessibilityComponent() =
        ComponentName(this, AssistantAccessibilityService::class.java)

    /**
     * El servicio está activado en Ajustes. Se lee la lista del sistema (no la
     * instancia del servicio) porque la instancia es null hasta que se conecta.
     */
    private fun isAccessibilityServiceEnabled(): Boolean {
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val component = accessibilityComponent()
        return enabled.split(':').any {
            ComponentName.unflattenFromString(it) == component
        }
    }

    private fun startSettings(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            Log.w(TAG, "Could not open settings ${intent.action}", e)
            false
        }
    }

    /**
     * Abre la pantalla de este servicio dentro de Accesibilidad (Android 14+).
     * Si el sistema o el fabricante no la tiene, abre la lista de Accesibilidad.
     */
    private fun openAccessibilityServiceSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= 34) {
            val details = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS").apply {
                putExtra(
                    "android.provider.extra.ACCESSIBILITY_SERVICE_COMPONENT_NAME",
                    accessibilityComponent().flattenToString()
                )
            }
            if (startSettings(details)) {
                Log.d(TAG, "Opened accessibility service details")
                return true
            }
        }
        Log.d(TAG, "Opening accessibility settings list")
        return startSettings(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
    }

    /** ¿Es lamb el asistente digital del teléfono? (el que abre la pulsación larga del botón de encendido) */
    private fun isDefaultAssistant(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val roles = getSystemService(Context.ROLE_SERVICE) as RoleManager
            if (roles.isRoleAvailable(RoleManager.ROLE_ASSISTANT)) {
                return roles.isRoleHeld(RoleManager.ROLE_ASSISTANT)
            }
        }
        val current = Settings.Secure.getString(contentResolver, "assistant")
        return current?.startsWith("$packageName/") == true
    }

    /** Abre "Aplicación de asistente digital" (o, si el fabricante no la tiene, las aplicaciones predeterminadas) */
    private fun openAssistantSettings(): Boolean =
        startSettings(Intent(Settings.ACTION_VOICE_INPUT_SETTINGS)) ||
            startSettings(Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)) ||
            startSettings(Intent(Settings.ACTION_SETTINGS))

    private fun requestIgnoreBatteryOptimizations(): Boolean {
        val request = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:$packageName")
        }
        if (startSettings(request)) return true
        return startSettings(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
    }
}
