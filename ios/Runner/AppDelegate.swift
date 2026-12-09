import Flutter
import UIKit

/// Punto de entrada de iOS (ciclo de vida por escenas, obligatorio desde iOS 27).
///
/// Implementa en Swift los canales nativos que en Android están en Kotlin
/// (`MainActivity.kt`), con los mismos nombres de método y códigos de error
/// para que el código Dart funcione igual en las dos plataformas:
/// - `com.accessibilityapp/whatsapp`: abrir WhatsApp y chats por número
/// - `com.accessibilityapp/system_info`: hora, fecha y batería
///
/// iOS no permite automatizar WhatsApp (no hay AccessibilityService): solo se
/// abre la app o un chat con el esquema `whatsapp://`. Para poder consultar
/// si está instalada, `Info.plist` declara `whatsapp` en
/// `LSApplicationQueriesSchemes`.
///
/// Con el motor implícito no hay `rootViewController` al arrancar, así que los
/// canales se registran en `didInitializeImplicitFlutterEngine`.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LambNativeChannels") {
      let messenger = registrar.messenger()
      setUpWhatsAppChannel(messenger)
      setUpSystemInfoChannel(messenger)
    } else {
      NSLog("[AppDelegate] Could not get a plugin registrar: native channels not registered")
    }
  }

  // MARK: - WhatsApp

  private func setUpWhatsAppChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.accessibilityapp/whatsapp",
      binaryMessenger: messenger
    )

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }

      switch call.method {
      case "isWhatsAppInstalled":
        result(self.isWhatsAppInstalled())

      case "openWhatsApp":
        NSLog("[WhatsApp] Opening WhatsApp")
        self.open(
          "whatsapp://",
          failureCode: "WHATSAPP_OPEN_FAILED",
          result: result
        )

      case "openChatByPhone":
        let args = call.arguments as? [String: Any]
        let phone = (args?["phone"] as? String) ?? ""
        // Solo dígitos, con código de país (sin "+")
        let digits = phone.filter { $0.isNumber }

        if digits.isEmpty {
          result(FlutterError(
            code: "INVALID_PHONE",
            message: "Phone number cannot be empty",
            details: nil
          ))
          return
        }

        NSLog("[WhatsApp] Opening chat for phone: %@", digits)
        self.open(
          "whatsapp://send?phone=\(digits)",
          failureCode: "CHAT_OPEN_FAILED",
          result: result
        )

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func isWhatsAppInstalled() -> Bool {
    guard let url = URL(string: "whatsapp://") else { return false }
    return UIApplication.shared.canOpenURL(url)
  }

  /// Abre [urlString]; si WhatsApp no está instalado responde `NOT_FOUND`
  private func open(_ urlString: String, failureCode: String, result: @escaping FlutterResult) {
    guard let url = URL(string: urlString), UIApplication.shared.canOpenURL(url) else {
      NSLog("[WhatsApp] WhatsApp not installed (or whatsapp scheme not declared)")
      result(FlutterError(
        code: "NOT_FOUND",
        message: "WhatsApp is not installed on this device",
        details: nil
      ))
      return
    }

    UIApplication.shared.open(url, options: [:]) { success in
      if success {
        result(nil)
      } else {
        NSLog("[WhatsApp] open(url) returned false")
        result(FlutterError(
          code: failureCode,
          message: "Failed to open WhatsApp",
          details: nil
        ))
      }
    }
  }

  // MARK: - System info

  private func setUpSystemInfoChannel(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.accessibilityapp/system_info",
      binaryMessenger: messenger
    )

    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getTime":
        result(AppDelegate.accessibleTime())

      case "getDate":
        result(AppDelegate.accessibleDate())

      case "getBatteryLevel":
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        if level < 0 {
          result(FlutterError(
            code: "BATTERY_ERROR",
            message: "Battery level unavailable",
            details: nil
          ))
        } else {
          result(Int((level * 100).rounded()))
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// "10:30 de la mañana": mismo formato que Android, pensado para TTS
  private static func accessibleTime() -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
    let hour = parts.hour ?? 0
    let minute = parts.minute ?? 0

    let period: String
    if hour < 12 {
      period = "de la mañana"
    } else if hour < 20 {
      period = "de la tarde"
    } else {
      period = "de la noche"
    }

    let hour12 = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour)
    return String(format: "%d:%02d %@", hour12, minute, period)
  }

  /// "9 de diciembre de 2026": mismo formato que Android
  private static func accessibleDate() -> String {
    let months = [
      "enero", "febrero", "marzo", "abril", "mayo", "junio",
      "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
    ]
    let parts = Calendar.current.dateComponents([.day, .month, .year], from: Date())
    let month = months[max(0, min(11, (parts.month ?? 1) - 1))]
    return "\(parts.day ?? 1) de \(month) de \(parts.year ?? 2026)"
  }
}
