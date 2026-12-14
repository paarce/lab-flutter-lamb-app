/// Buscar e instalar versiones nuevas de lamb (Firebase App Distribution)
library;

/// Qué encontró la búsqueda de actualizaciones
enum AppUpdateCheck {
  /// Ya tiene la última versión
  upToDate,

  /// Hay una versión más nueva
  available,

  /// El tester aún no inició sesión con Google (una sola vez por teléfono)
  signInNeeded,

  /// Falta activar "Firebase App Testers API" en Google Cloud (lo hace el desarrollador)
  apiDisabled,

  /// Sin internet o Firebase no responde
  network,

  /// Cualquier otro fallo
  failed,

  /// iPhone
  unsupported,
}

class AppUpdateCheckResult {
  final AppUpdateCheck check;

  /// Número de versión instalada (build number)
  final int currentBuild;

  /// Número de la versión nueva, si hay
  final int? newBuild;

  const AppUpdateCheckResult(this.check, {this.currentBuild = 0, this.newBuild});
}

/// Cómo va la instalación (se consulta cada pocos segundos)
enum AppUpdateState { idle, downloading, downloaded, failed }

class AppUpdateProgress {
  final AppUpdateState state;
  final int percent;

  /// Por qué falló: `download_failed`, `install_failed`, `install_canceled`, `network`...
  final String? failure;

  const AppUpdateProgress(this.state, {this.percent = 0, this.failure});
}

/// Cómo empezó la instalación
enum AppUpdateStart {
  /// Descarga en marcha y accesibilidad pulsará los cuadros del sistema
  started,

  /// Descarga en marcha, pero sin accesibilidad: hay que pulsar los cuadros a mano
  startedManual,

  signInNeeded,
  failed,
  unsupported,
}
