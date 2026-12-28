import Flutter
import UIKit

public final class FlutterMobileSecurityKitPlugin: NSObject, FlutterPlugin {
    private weak var window: UIWindow?
    private let curtain = UIView()
    private var registrar: FlutterPluginRegistrar?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "org.vigortech/security", binaryMessenger: registrar.messenger())
        let plugin = FlutterMobileSecurityKitPlugin()
        plugin.registrar = registrar
        registrar.addMethodCallDelegate(plugin, channel: channel)
        registrar.publish(plugin)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "risk":
            #if targetEnvironment(simulator)
            result(nil)
            #else
            let markers = ["/Applications/Cydia.app", "/Library/MobileSubstrate/MobileSubstrate.dylib", "/var/jb", "/usr/sbin/sshd"]
            result(markers.contains { FileManager.default.fileExists(atPath: $0) })
            #endif
        case "shield":
            guard call.arguments as? Bool == true else { reset(); result(nil); return }
            guard let host = registrar?.viewController?.viewIfLoaded?.window,
                  let scene = host.windowScene else {
                result(FlutterError(code: "unavailable", message: "No foreground window", details: nil))
                return
            }
            reset()
            window = host
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(hide), name: UIScene.willDeactivateNotification, object: scene)
            center.addObserver(self, selector: #selector(show), name: UIScene.didActivateNotification, object: scene)
            if scene.activationState != .foregroundActive { hide() }
            result(nil)
        default: result(FlutterMethodNotImplemented)
        }
    }

    @objc private func hide() {
        guard let host = window else { return }
        curtain.frame = host.bounds
        curtain.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        curtain.backgroundColor = .black
        host.addSubview(curtain)
    }

    @objc private func show() { curtain.removeFromSuperview() }

    private func reset() {
        NotificationCenter.default.removeObserver(self)
        show()
        window = nil
    }

    public func detachFromEngine(for registrar: FlutterPluginRegistrar) { reset(); self.registrar = nil }
}
