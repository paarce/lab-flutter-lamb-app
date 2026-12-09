/// Contacto de la agenda del teléfono (solo lo necesario para WhatsApp)
///
/// Se lee del dispositivo y no se guarda: lo único que persiste la app son los
/// favoritos (`Contact`, en Hive), con el nombre y el número ya normalizado.
library;

/// Un número de teléfono de un contacto, ya en formato internacional
class DevicePhone {
  /// Tal como está en la agenda ("600 11 22 33")
  final String raw;

  /// Formato internacional con prefijo: "+34600112233"
  final String international;

  /// Es un móvil (por la etiqueta de la agenda o por el rango del número)
  final bool isMobile;

  /// Etiqueta legible para mostrar ("Móvil", "Casa", "Trabajo"...)
  final String? label;

  const DevicePhone({
    required this.raw,
    required this.international,
    required this.isMobile,
    this.label,
  });

  @override
  String toString() => 'DevicePhone($international, mobile: $isMobile)';
}

class DeviceContact {
  /// Identificador del contacto en la agenda del dispositivo
  final String id;
  final String name;

  /// Números válidos, sin repetidos
  final List<DevicePhone> phones;

  const DeviceContact({
    required this.id,
    required this.name,
    required this.phones,
  });

  /// Móviles distintos del contacto
  List<DevicePhone> get mobiles => phones.where((p) => p.isMobile).toList();

  /// Número a usar **sin preguntar**:
  /// - el único móvil, si hay uno; o
  /// - el único número, si el contacto solo tiene uno.
  ///
  /// `null` si hay que elegir (varios móviles, o varios números y ningún móvil)
  /// o si el contacto no tiene números.
  DevicePhone? get autoPhone {
    final mobile = mobiles;
    if (mobile.length == 1) return mobile.first;
    if (mobile.isEmpty && phones.length == 1) return phones.first;
    return null;
  }

  /// Hay que preguntar qué número usar
  bool get needsPhoneChoice => phones.isNotEmpty && autoPhone == null;

  /// Números entre los que preguntar: los móviles si hay varios; si no, todos
  List<DevicePhone> get phoneChoices {
    final mobile = mobiles;
    return mobile.length > 1 ? mobile : phones;
  }

  @override
  String toString() => 'DeviceContact($name, ${phones.length} phones)';
}
