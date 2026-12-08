internal import NitroModules
import UIKit

final class HybridHaptics: HybridHapticsSpec {
  private static let styles: [UIImpactFeedbackGenerator.FeedbackStyle] = [.light, .medium, .heavy, .soft, .rigid]

  func impact(style: Double, intensity: Double) throws {
    // React Nitro runs synchronous app JavaScript on the main thread.
    MainActor.assumeIsolated {
      let index = max(0, min(Self.styles.count - 1, Int(style)))
      UIImpactFeedbackGenerator(style: Self.styles[index]).impactOccurred(intensity: CGFloat(max(0, min(1, intensity))))
    }
  }

  func selection() throws {
    MainActor.assumeIsolated {
      UISelectionFeedbackGenerator().selectionChanged()
    }
  }

  func notify(kind: Double) throws {
    MainActor.assumeIsolated {
      let types: [UINotificationFeedbackGenerator.FeedbackType] = [.success, .warning, .error]
      UINotificationFeedbackGenerator().notificationOccurred(types[max(0, min(2, Int(kind)))])
    }
  }
}
