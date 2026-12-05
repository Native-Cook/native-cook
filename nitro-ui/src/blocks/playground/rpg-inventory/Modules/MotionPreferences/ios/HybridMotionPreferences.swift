internal import NitroModules
import UIKit

final class HybridMotionPreferences: HybridMotionPreferencesSpec {
  func isReducedMotionEnabled() throws -> Bool {
    // React Nitro runs synchronous app JavaScript on the main thread.
    MainActor.assumeIsolated {
      UIAccessibility.isReduceMotionEnabled
    }
  }
}
