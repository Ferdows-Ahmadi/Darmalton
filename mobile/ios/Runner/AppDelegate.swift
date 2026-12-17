import Flutter
import UIKit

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
    let mailChannel = FlutterMethodChannel(
      name: "darmalton/mail", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    mailChannel.setMethodCallHandler { call, result in
      guard call.method == "openInbox" else { result(FlutterMethodNotImplemented); return }
      guard let url = URL(string: "message://") else { result(false); return }
      UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
    }
    let shareChannel = FlutterMethodChannel(
      name: "darmalton/share",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    shareChannel.setMethodCallHandler { call, result in
      guard call.method == "pack" else { result(FlutterMethodNotImplemented); return }
      guard let text = call.arguments as? String, !text.isEmpty else {
        result(FlutterError(code: "EMPTY", message: "Nothing to share", details: nil)); return
      }
      guard let window = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .filter({ $0.activationState == .foregroundActive })
        .flatMap({ $0.windows }).first(where: { $0.isKeyWindow }),
        var presenter = window.rootViewController else {
        result(FlutterError(code: "UNAVAILABLE", message: "Sharing unavailable", details: nil)); return
      }
      while let presented = presenter.presentedViewController { presenter = presented }
      let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      sheet.popoverPresentationController?.sourceView = presenter.view
      sheet.popoverPresentationController?.sourceRect = CGRect(
        x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
      presenter.present(sheet, animated: true) { result(nil) }
    }
  }
}
