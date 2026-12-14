import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/app_update.dart';

/// Busca e instala versiones nuevas de lamb con el SDK de Firebase App Distribution
/// (ver `AppUpdater.kt`). El tester inicia sesión con Google una vez; después la
/// app sabe si hay versión nueva, la descarga y, con accesibilidad, pulsa los
/// cuadros de instalación de Android.
abstract class AppUpdateService {
  Future<AppUpdateCheckResult> check();

  /// Abre el inicio de sesión de Google. `true` si quedó iniciada.
  Future<bool> signIn();

  Future<AppUpdateStart> install();

  Future<AppUpdateProgress> progress();

  /// Versión instalada (build number)
  Future<int> currentBuild();

  /// Versión desde la que se empezó a actualizar, o 0
  Future<int> startedFromBuild();

  Future<void> clearStartedFrom();
}

class PlatformAppUpdateService implements AppUpdateService {
  static const _channel = MethodChannel('com.accessibilityapp/app_update');

  @override
  Future<AppUpdateCheckResult> check() async {
    if (!Platform.isAndroid) return const AppUpdateCheckResult(AppUpdateCheck.unsupported);
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('checkForUpdate');
      final code = map?['code'] as String?;
      developer.log('Check result: $code', name: 'AppUpdateService');
      return AppUpdateCheckResult(
        switch (code) {
          'up_to_date' => AppUpdateCheck.upToDate,
          'available' => AppUpdateCheck.available,
          'signin_needed' => AppUpdateCheck.signInNeeded,
          'api_disabled' => AppUpdateCheck.apiDisabled,
          'network' => AppUpdateCheck.network,
          _ => AppUpdateCheck.failed,
        },
        currentBuild: (map?['current'] as num?)?.toInt() ?? 0,
        newBuild: (map?['new'] as num?)?.toInt(),
      );
    } on PlatformException catch (e, stackTrace) {
      developer.log('Check failed', name: 'AppUpdateService', error: e, stackTrace: stackTrace);
      return const AppUpdateCheckResult(AppUpdateCheck.failed);
    }
  }

  @override
  Future<bool> signIn() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<String>('signIn') == 'ok';
    } on PlatformException catch (e) {
      developer.log('Sign in failed', name: 'AppUpdateService', error: e);
      return false;
    }
  }

  @override
  Future<AppUpdateStart> install() async {
    if (!Platform.isAndroid) return AppUpdateStart.unsupported;
    try {
      return switch (await _channel.invokeMethod<String>('installUpdate')) {
        'started' => AppUpdateStart.started,
        'started_manual' => AppUpdateStart.startedManual,
        'signin_needed' => AppUpdateStart.signInNeeded,
        _ => AppUpdateStart.failed,
      };
    } on PlatformException catch (e) {
      developer.log('Install failed to start', name: 'AppUpdateService', error: e);
      return AppUpdateStart.failed;
    }
  }

  @override
  Future<AppUpdateProgress> progress() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('updateState');
      return AppUpdateProgress(
        switch (map?['state']) {
          'downloading' => AppUpdateState.downloading,
          'downloaded' => AppUpdateState.downloaded,
          'failed' => AppUpdateState.failed,
          _ => AppUpdateState.idle,
        },
        percent: (map?['percent'] as num?)?.toInt() ?? 0,
        failure: map?['failure'] as String?,
      );
    } on PlatformException {
      return const AppUpdateProgress(AppUpdateState.idle);
    }
  }

  @override
  Future<int> currentBuild() async {
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('currentVersion');
      return (map?['code'] as num?)?.toInt() ?? 0;
    } on PlatformException {
      return 0;
    }
  }

  @override
  Future<int> startedFromBuild() async {
    if (!Platform.isAndroid) return 0;
    try {
      return (await _channel.invokeMethod<num>('startedFromBuild'))?.toInt() ?? 0;
    } on PlatformException {
      return 0;
    }
  }

  @override
  Future<void> clearStartedFrom() async {
    try {
      await _channel.invokeMethod<void>('clearStartedFrom');
    } on PlatformException {
      // No pasa nada: se vuelve a intentar al abrir
    }
  }
}
