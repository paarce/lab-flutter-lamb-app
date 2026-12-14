package com.accessibilityapp.lamb

import android.content.Context
import android.os.Build
import android.util.Log
import com.google.firebase.appdistribution.FirebaseAppDistribution
import com.google.firebase.appdistribution.FirebaseAppDistributionException
import com.google.firebase.appdistribution.UpdateStatus

/**
 * Busca e instala versiones nuevas de lamb distribuidas con Firebase App Distribution.
 *
 * Usa el SDK oficial de Firebase (beta): el tester inicia sesión con su cuenta de
 * Google **una sola vez**; después el SDK sabe si hay una versión más nueva, la
 * descarga y le pide a Android instalarla. Android siempre enseña su propio cuadro
 * de confirmación; ahí actúa [AppUpdateConfirmer] (accesibilidad) para que el usuario
 * no tenga que pulsarlo.
 *
 * Códigos que recibe Flutter:
 * - `up_to_date`      ya tiene la última versión
 * - `available`       hay una versión más nueva (con su número)
 * - `signin_needed`   el tester aún no inició sesión con Google
 * - `api_disabled`    falta activar "Firebase App Testers API" en Google Cloud
 * - `network`         sin internet o Firebase no responde
 * - `error`           cualquier otro fallo
 *
 * El proceso de la app **se reinicia al instalarse**, así que el resultado final no
 * llega aquí: antes de empezar se guarda la versión de partida y, al abrir la app,
 * Flutter compara ([startedFromBuild]).
 */
object AppUpdater {
    private const val TAG = "AppUpdate"
    private const val PREFS = "lamb_update"
    private const val KEY_FROM = "started_from_build"

    /** Estado de la instalación en curso, que Flutter consulta cada pocos segundos */
    @Volatile var state = "idle"        // idle | downloading | downloaded | failed
        private set
    @Volatile var percent = 0
        private set
    @Volatile var failure: String? = null
        private set

    fun currentBuild(context: Context): Long {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()
    }

    fun currentName(context: Context): String =
        context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: ""

    /** Versión desde la que se empezó a actualizar (0 si no hay actualización pendiente de avisar) */
    fun startedFromBuild(context: Context): Long =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(KEY_FROM, 0L)

    fun clearStartedFrom(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY_FROM).apply()
    }

    fun signedIn(): Boolean = try {
        FirebaseAppDistribution.getInstance().isTesterSignedIn
    } catch (e: Exception) {
        Log.w(TAG, "SDK not available", e)
        false
    }

    /** Hay un inicio de sesión de Google en curso (el navegador está abierto) */
    @Volatile private var signInStartedAt = 0L
    @Volatile private var signInLeftApp = false

    fun markLeftApp() {
        if (signInPending()) signInLeftApp = true
    }

    private fun signInPending() = signInStartedAt != 0L && System.currentTimeMillis() - signInStartedAt < 5 * 60_000L

    /**
     * Al volver a lamb tras el inicio de sesión. La página de Firebase debería llevar de
     * vuelta a la app saltando a un enlace de lamb; Samsung Internet no lo hace y el SDK
     * se queda esperando. Este salto lo hace lamb por su cuenta (el mismo enlace que
     * habría abierto la página). Si el tester no llegó a iniciar sesión, la siguiente
     * consulta falla y se le vuelve a pedir.
     */
    fun resumeSignInIfNeeded(context: Context) {
        if (!signInPending() || !signInLeftApp) return
        signInStartedAt = 0L
        signInLeftApp = false
        Log.d(TAG, "Back from the browser: finishing the sign-in by hand")
        try {
            context.startActivity(
                android.content.Intent(
                    android.content.Intent.ACTION_VIEW,
                    android.net.Uri.parse("intent://appdistribution/${context.packageName}")
                ).setPackage(context.packageName).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (e: Exception) {
            Log.w(TAG, "Could not finish the sign-in", e)
        }
    }

    fun signIn(onDone: (String) -> Unit) {
        signInStartedAt = System.currentTimeMillis()
        signInLeftApp = false
        try {
            FirebaseAppDistribution.getInstance().signInTester()
                .addOnSuccessListener {
                    signInStartedAt = 0L
                    onDone("ok")
                }
                .addOnFailureListener {
                    signInStartedAt = 0L
                    onDone(codeOf(it))
                }
        } catch (e: Exception) {
            Log.w(TAG, "Sign in failed", e)
            onDone("error")
        }
    }

    fun check(context: Context, onDone: (Map<String, Any?>) -> Unit) {
        val current = currentBuild(context)
        try {
            val fad = FirebaseAppDistribution.getInstance()
            if (!fad.isTesterSignedIn) {
                onDone(mapOf("code" to "signin_needed", "current" to current))
                return
            }
            fad.checkForNewRelease()
                .addOnSuccessListener { release ->
                    if (release == null || release.versionCode <= current) {
                        Log.d(TAG, "Up to date (current=$current)")
                        onDone(mapOf("code" to "up_to_date", "current" to current))
                    } else {
                        Log.d(TAG, "New release ${release.displayVersion} (${release.versionCode}), current=$current")
                        onDone(
                            mapOf(
                                "code" to "available",
                                "current" to current,
                                "new" to release.versionCode,
                                "name" to release.displayVersion,
                            )
                        )
                    }
                }
                .addOnFailureListener {
                    Log.w(TAG, "Check failed", it)
                    onDone(mapOf("code" to codeOf(it), "current" to current))
                }
        } catch (e: Exception) {
            Log.w(TAG, "Check failed", e)
            onDone(mapOf("code" to "error", "current" to current))
        }
    }

    /**
     * Descarga e instala la versión nueva. Vuelve enseguida: el avance se consulta
     * con [state]. [autoConfirm]: pulsar los cuadros de Android con accesibilidad.
     */
    fun install(context: Context, service: AssistantAccessibilityService?, onStarted: (String) -> Unit) {
        try {
            val fad = FirebaseAppDistribution.getInstance()
            if (!fad.isTesterSignedIn) {
                onStarted("signin_needed")
                return
            }
            state = "downloading"
            percent = 0
            failure = null
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putLong(KEY_FROM, currentBuild(context)).apply()

            val autoConfirm = service != null
            service?.appUpdateConfirmer?.start()

            fad.updateApp()
                .addOnProgressListener { progress ->
                    when (progress.updateStatus) {
                        UpdateStatus.DOWNLOADING -> {
                            val total = progress.apkFileTotalBytes
                            if (total > 0) percent = (100 * progress.apkBytesDownloaded / total).toInt()
                            state = "downloading"
                        }
                        UpdateStatus.DOWNLOADED -> {
                            percent = 100
                            state = "downloaded"
                        }
                        UpdateStatus.DOWNLOAD_FAILED -> fail("download_failed", service)
                        UpdateStatus.INSTALL_FAILED -> fail("install_failed", service)
                        UpdateStatus.INSTALL_CANCELED -> fail("install_canceled", service)
                        UpdateStatus.UPDATE_CANCELED -> fail("update_canceled", service)
                        UpdateStatus.NEW_RELEASE_CHECK_FAILED -> fail("network", service)
                        UpdateStatus.NEW_RELEASE_NOT_AVAILABLE -> fail("up_to_date", service)
                        else -> Log.d(TAG, "Update status: ${progress.updateStatus}")
                    }
                    Log.d(TAG, "Progress: ${progress.updateStatus} $percent%")
                }
                .addOnFailureListener { fail(codeOf(it), service) }

            onStarted(if (autoConfirm) "started" else "started_manual")
        } catch (e: Exception) {
            Log.w(TAG, "Install failed to start", e)
            fail("error", service)
            onStarted("error")
        }
    }

    private fun fail(code: String, service: AssistantAccessibilityService?) {
        Log.w(TAG, "Update failed: $code")
        state = "failed"
        failure = code
        service?.appUpdateConfirmer?.stop()
        // Falló: no hay actualización que anunciar al reabrir
    }

    private fun codeOf(error: Exception): String {
        val status = (error as? FirebaseAppDistributionException)?.errorCode
        return when (status) {
            FirebaseAppDistributionException.Status.AUTHENTICATION_FAILURE,
            FirebaseAppDistributionException.Status.AUTHENTICATION_CANCELED -> "signin_needed"
            FirebaseAppDistributionException.Status.NETWORK_FAILURE -> "network"
            FirebaseAppDistributionException.Status.API_DISABLED -> "api_disabled"
            FirebaseAppDistributionException.Status.DOWNLOAD_FAILURE -> "download_failed"
            FirebaseAppDistributionException.Status.INSTALLATION_FAILURE -> "install_failed"
            FirebaseAppDistributionException.Status.INSTALLATION_CANCELED -> "install_canceled"
            FirebaseAppDistributionException.Status.UPDATE_NOT_AVAILABLE -> "up_to_date"
            else -> "error"
        }
    }
}
