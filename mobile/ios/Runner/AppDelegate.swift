import Flutter
import UIKit
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let passkeyChannelName = "valufi/passkeys"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: passkeyChannelName,
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "register", "authenticate":
          guard let options = call.arguments as? [String: Any], !options.isEmpty else {
            result(
              FlutterError(
                code: "INVALID_OPTIONS",
                message: "Missing WebAuthn options payload.",
                details: nil
              )
            )
            return
          }
          // Unverified compilation on Windows; requires macOS/Xcode, iOS 16+,
          // production RP ID, and Associated Domains (webcredentials:<rpId>).
          result(
            FlutterError(
              code: "DOMAIN_CONFIG_REQUIRED",
              message: "iOS AuthenticationServices passkeys require Associated Domains and production RP ID.",
              details: nil
            )
          )
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
