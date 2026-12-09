/// Cada cosa que la app necesita del teléfono y que "Estado del teléfono"
/// muestra a quien ayuda al usuario
enum PhoneCheckId {
  microphone,
  contacts,
  photos,
  notifications,
  accessibility,
  battery;

  /// Nombre corto para la lista
  String get title {
    switch (this) {
      case PhoneCheckId.microphone:
        return 'Micrófono';
      case PhoneCheckId.contacts:
        return 'Contactos';
      case PhoneCheckId.photos:
        return 'Fotos';
      case PhoneCheckId.notifications:
        return 'Avisos';
      case PhoneCheckId.accessibility:
        return 'Control remoto (Accesibilidad)';
      case PhoneCheckId.battery:
        return 'Batería sin restricciones';
    }
  }

  /// Para qué sirve (una frase, sin tecnicismos)
  String get reason {
    switch (this) {
      case PhoneCheckId.microphone:
        return 'Para hablarle a la aplicación y preguntar sobre las fotos.';
      case PhoneCheckId.contacts:
        return 'Para abrir el chat de WhatsApp de la persona que se elija.';
      case PhoneCheckId.photos:
        return 'Para leer en voz alta las fotos que el usuario elija.';
      case PhoneCheckId.notifications:
        return 'Para mostrar el aviso mientras se comparte la pantalla.';
      case PhoneCheckId.accessibility:
        return 'Permite tocar la pantalla desde el otro dispositivo. '
            'Sin esto solo se puede verla.';
      case PhoneCheckId.battery:
        return 'Evita que el teléfono corte la sesión remota para ahorrar batería.';
    }
  }

  /// `true` si sin esto una función principal no funciona
  bool get isRequired =>
      this != PhoneCheckId.notifications && this != PhoneCheckId.battery;

  /// Texto del botón que lo arregla
  String get fixLabel {
    switch (this) {
      case PhoneCheckId.accessibility:
        return 'Activar en Ajustes';
      case PhoneCheckId.battery:
        return 'Quitar restricción';
      default:
        return 'Permitir';
    }
  }
}

enum PhoneCheckState {
  /// Todo concedido
  granted,

  /// Concedido solo en parte (ej. "solo algunas fotos")
  limited,

  /// Falta, pero el sistema todavía puede preguntar
  denied,

  /// Denegado para siempre: solo se cambia desde Ajustes
  blocked;

  bool get isOk => this == granted || this == limited;
}

class PhoneCheck {
  final PhoneCheckId id;
  final PhoneCheckState state;

  const PhoneCheck(this.id, this.state);

  bool get isOk => state.isOk;
}
