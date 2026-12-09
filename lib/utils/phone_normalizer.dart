import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Convierte números de la agenda al formato internacional que necesita WhatsApp
///
/// La agenda guarda los números de mil maneras: `600 11 22 33`, `+34 600…`,
/// `0034600…`, `(600) 112-233`. WhatsApp necesita el prefijo del país
/// (`34600112233`), así que se normalizan con `phone_numbers_parser`.
///
/// Los números **sin prefijo** se interpretan como de [defaultRegion]. El
/// parser también quita el "0" de marcación nacional: en Venezuela,
/// `0414 123 4567` pasa a `+584141234567` (sin ese 0 en medio, WhatsApp no
/// encontraría el número).
class PhoneNormalizer {
  /// País de los números sin prefijo: **Venezuela (+58)**.
  ///
  /// Es fijo a propósito y no sale del idioma del teléfono: un usuario
  /// venezolano con el móvil en español de España o en inglés tendría los
  /// `0414…` interpretados como números de otro país, y esos contactos
  /// desaparecerían. Cambiar aquí para usar la app en otra región.
  static const IsoCode defaultRegion = IsoCode.VE;

  /// "+584141234567", o `null` si no es un número válido
  static String? toInternational(String raw, {IsoCode region = defaultRegion}) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    // 1) Con prefijo internacional ("+34…", "0034…")
    // 2) Número nacional, sin prefijo, del país del teléfono
    final attempts = <PhoneNumber Function()>[
      () => PhoneNumber.parse(cleaned, callerCountry: region),
      () => PhoneNumber.parse(cleaned, destinationCountry: region),
    ];

    for (final attempt in attempts) {
      try {
        final number = attempt();
        if (number.isValid()) return number.international;
      } catch (_) {
        // Formato que el parser no entiende: probar el siguiente intento
      }
    }
    return null;
  }

  /// El número es de un móvil según su rango (no según la etiqueta de la agenda)
  static bool looksLikeMobile(String international) {
    try {
      return PhoneNumber.parse(international).isValid(type: PhoneNumberType.mobile);
    } catch (_) {
      return false;
    }
  }
}
