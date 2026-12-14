import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';

import '../models/whatsapp_unread.dart';

/// Lee de WhatsApp qué chats tienen mensajes sin leer (Funcionalidad 14)
///
/// WhatsApp no tiene API para cuentas personales: el servicio de accesibilidad
/// abre WhatsApp, pulsa el filtro "No leídos" y lee la lista, como haría una
/// persona (ver `WhatsAppUnreadReader.kt`). Solo sale el nombre, la hora y el
/// número de cada fila, nunca el texto de los mensajes.
abstract class WhatsAppUnreadService {
  Future<WhatsAppUnreadReading> readUnreadChats();

  /// Abre WhatsApp con todos los chats (filtro "Todos") y se queda en WhatsApp. `filterRestored`
  /// dice si se pudo comprobar que quedó en "Todos".
  Future<WhatsAppUnreadReading> showAllChats();

  /// ¿Quedó WhatsApp con un filtro que no es "Todos" la última vez (por un fallo a mitad)?
  Future<bool> filterNeedsReset();
}

class PlatformWhatsAppUnreadService implements WhatsAppUnreadService {
  static const _channel = MethodChannel('com.accessibilityapp/whatsapp_unread');

  @override
  Future<WhatsAppUnreadReading> readUnreadChats() async {
    if (!Platform.isAndroid) return const WhatsAppUnreadReading(WhatsAppUnreadResult.unsupported);
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('readUnreadChats');
      final code = map?['code'] as String?;
      final chats = [
        for (final item in (map?['chats'] as List<Object?>? ?? const []))
          if (item is Map<Object?, Object?>) UnreadChat.fromMap(item),
      ].where((c) => c.name.isNotEmpty).toList();
      // Solo cuántos, nunca los nombres, en el registro
      developer.log('Read result: $code (${chats.length} chats)', name: 'WhatsAppUnreadService');
      return WhatsAppUnreadReading(_result(code), chats, map?['restored'] as bool? ?? true);
    } on PlatformException catch (e, stackTrace) {
      developer.log('Read failed', name: 'WhatsAppUnreadService', error: e, stackTrace: stackTrace);
      return const WhatsAppUnreadReading(WhatsAppUnreadResult.listNotFound);
    }
  }

  @override
  Future<WhatsAppUnreadReading> showAllChats() async {
    if (!Platform.isAndroid) return const WhatsAppUnreadReading(WhatsAppUnreadResult.unsupported);
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>('showAllChats');
      developer.log('Show all chats: ${map?['code']} restored=${map?['restored']}', name: 'WhatsAppUnreadService');
      return WhatsAppUnreadReading(_result(map?['code'] as String?), const [], map?['restored'] as bool? ?? true);
    } on PlatformException catch (e, stackTrace) {
      developer.log('Show all chats failed', name: 'WhatsAppUnreadService', error: e, stackTrace: stackTrace);
      return const WhatsAppUnreadReading(WhatsAppUnreadResult.listNotFound, [], false);
    }
  }

  @override
  Future<bool> filterNeedsReset() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('filterDirty') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static WhatsAppUnreadResult _result(String? code) => switch (code) {
        'ok' => WhatsAppUnreadResult.ok,
        'service_off' => WhatsAppUnreadResult.serviceOff,
        'not_installed' => WhatsAppUnreadResult.notInstalled,
        'not_registered' => WhatsAppUnreadResult.notRegistered,
        'locked' => WhatsAppUnreadResult.locked,
        'filter_not_found' => WhatsAppUnreadResult.filterNotFound,
        'timeout' => WhatsAppUnreadResult.timeout,
        'busy' => WhatsAppUnreadResult.busy,
        _ => WhatsAppUnreadResult.listNotFound,
      };
}
