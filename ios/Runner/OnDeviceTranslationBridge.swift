import Flutter
import Foundation
import SwiftUI
import Translation
import UIKit

/// On-phone translation for the Live Translator MiniApp step (Apple's
/// Translation framework). Text never leaves the phone.
///
/// Needs iOS 26 (a session for installed languages without any UI). iOS
/// downloads a language only through its own sheet, after the user agrees:
/// `requestDownload` shows that sheet (the user taps a Download button);
/// otherwise they add it in Settings → Apps → Translate.
///
/// `status {source, target}` → "installed" | "downloadable" | "unsupported" |
/// "needs_newer_os" (before iOS 26).
/// `download` → false (no silent downloads on iOS).
/// `requestDownload {source, target}` → true when Apple's sheet ended with the
/// languages ready.
/// `translate {source, target, text}` → the translation.
/// `close` → drops the sessions.
final class OnDeviceTranslationBridge: NSObject {
  static let channelName = "xyz.brilliant.noa/on_device_translation"

  private var channel: FlutterMethodChannel?
  /// TranslationSession by "source|target" (iOS 26+; typed Any to compile
  /// for the iOS 17 deployment target).
  private var sessions: [String: Any] = [:]

  func register(with messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel = ch
    ch.setMethodCallHandler { [weak self] call, result in
      self?.onMethodCall(call, result: result)
    }
  }

  private func onMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    let source = (args?["source"] as? String) ?? ""
    let target = (args?["target"] as? String) ?? ""
    switch call.method {
    case "status":
      guard #available(iOS 26.0, *) else {
        result("needs_newer_os")
        return
      }
      Task {
        let status = await Self.status(source: source, target: target)
        await MainActor.run { result(status) }
      }
    case "download":
      result(false)
    case "requestDownload":
      guard #available(iOS 26.0, *) else {
        result(false)
        return
      }
      Task { @MainActor in
        result(await LanguageDownloadPrompt.show(source: source, target: target))
      }
    case "translate":
      guard #available(iOS 26.0, *) else {
        result(FlutterError(code: "unsupported", message: "Needs iOS 26", details: nil))
        return
      }
      let text = (args?["text"] as? String) ?? ""
      let session = self.session(source: source, target: target)
      Task {
        do {
          let response = try await session.translate(text)
          await MainActor.run { result(response.targetText) }
        } catch {
          await MainActor.run {
            result(
              FlutterError(
                code: "translate_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    case "close":
      sessions.removeAll()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 26.0, *)
  private static func status(source: String, target: String) async -> String {
    let status = await LanguageAvailability().status(
      from: Locale.Language(identifier: source),
      to: Locale.Language(identifier: target))
    switch status {
    case .installed:
      return "installed"
    case .supported:
      return "downloadable"
    case .unsupported:
      return "unsupported"
    @unknown default:
      return "unsupported"
    }
  }

  @available(iOS 26.0, *)
  private func session(source: String, target: String) -> TranslationSession {
    let key = "\(source)|\(target)"
    if let existing = sessions[key] as? TranslationSession {
      return existing
    }
    let session = TranslationSession(
      installedSource: Locale.Language(identifier: source),
      target: Locale.Language(identifier: target))
    sessions[key] = session
    return session
  }
}

/// Apple's "download these languages?" sheet. Only a session from SwiftUI's
/// `translationTask` may ask for downloads, so a clear view is shown over the
/// app for as long as the sheet is up.
@available(iOS 26.0, *)
@MainActor
private enum LanguageDownloadPrompt {
  static func show(source: String, target: String) async -> Bool {
    guard let host = topViewController() else {
      return false
    }
    return await withCheckedContinuation { continuation in
      var hosting: UIHostingController<PromptView>?
      var finished = false
      let view = PromptView(
        source: Locale.Language(identifier: source),
        target: Locale.Language(identifier: target)
      ) { ready in
        guard !finished else { return }
        finished = true
        hosting?.dismiss(animated: false)
        continuation.resume(returning: ready)
      }
      let controller = UIHostingController(rootView: view)
      controller.view.backgroundColor = .clear
      controller.modalPresentationStyle = .overFullScreen
      hosting = controller
      host.present(controller, animated: false)
    }
  }

  private static func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var top = scene?.keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  struct PromptView: View {
    let source: Locale.Language
    let target: Locale.Language
    let done: @MainActor (Bool) -> Void

    var body: some View {
      Color.clear
        .translationTask(source: source, target: target) { session in
          let ready: Bool
          do {
            // Shows the sheet when a language is missing; throws if the user
            // cancels or the download fails.
            try await session.prepareTranslation()
            ready = true
          } catch {
            ready = false
          }
          await done(ready)
        }
    }
  }
}
