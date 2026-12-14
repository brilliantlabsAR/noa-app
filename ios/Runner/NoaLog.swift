import Foundation

/// Debug-only console logging. Release/profile builds compile to a no-op
/// so first-party `print` / `NSLog` cannot leak into store binaries.
enum NoaLog {
  static func debug(_ message: @autoclosure () -> String) {
    #if DEBUG
      print(message())
    #endif
  }
}
