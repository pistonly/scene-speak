import CFNetwork
import Flutter
import NaturalLanguage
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
    let channel = FlutterMethodChannel(
      name: "scene_speak/platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      if call.method == "isSimulator" {
        #if targetEnvironment(simulator)
          result(true)
        #else
          result(false)
        #endif
        return
      }
      if call.method == "identifyStudyLanguage" {
        guard let text = call.arguments as? String else {
          result(nil)
          return
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 8)
        result(Dictionary(uniqueKeysWithValues: hypotheses.map { ($0.key.rawValue, $0.value) }))
        return
      }
      if call.method == "isJapaneseKanji" {
        result((call.arguments as? String)?.canBeConverted(to: .shiftJIS) ?? false)
        return
      }
      guard call.method == "modelDownloadProxy" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let address = call.arguments as? String,
            let url = URL(string: address),
            let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue(),
            let proxies = CFNetworkCopyProxiesForURL(url as CFURL, settings)
              .takeRetainedValue() as? [[String: Any]],
            let proxy = proxies.first,
            let type = proxy[kCFProxyTypeKey as String] as? String,
            type == kCFProxyTypeHTTP as String || type == kCFProxyTypeHTTPS as String,
            let host = proxy[kCFProxyHostNameKey as String] as? String,
            let port = proxy[kCFProxyPortNumberKey as String] as? Int else {
        result(nil)
        return
      }
      result("\(host.contains(":") ? "[\(host)]" : host):\(port)")
    }
  }
}
