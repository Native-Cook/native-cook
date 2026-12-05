internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

/// Hosts the tgfx potion as a renderer view. Props are targets; the canvas eases on its
/// own display link.
final class HybridNativePotionView: HybridNativePotionViewSpec {
  typealias AllowedChildrenType = Never

  let view = PotionCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var kind: String = "" { didSet { view.kind = kind } }
  var tint: String = "#FF3366" { didSet { view.tint = tint } }
  var tintBase: String = "" { didSet { view.tintBase = tintBase } }
  var level: Double = 0.6 { didSet { view.level = CGFloat(level) } }
  var glow: Double = 0.6 { didSet { view.glow = CGFloat(glow) } }
  var aura: Double = 0 { didSet { view.aura = CGFloat(aura) } }
  var velocity: Double = 0 { didSet { view.velocity = CGFloat(velocity) } }
  var animating: Bool = true { didSet { view.animating = animating } }

  func prepare(
    kind: String, glassPath: String, maskPath: String, left: Double, right: Double, full: Double,
    empty: Double
  ) throws {
    guard !PotionCanvasView.has(kind: kind),
      let glass = FileManager.default.contents(atPath: Self.filePath(glassPath)),
      let mask = FileManager.default.contents(atPath: Self.filePath(maskPath))
    else { return }
    PotionCanvasView.register(
      kind: kind, glass: glass, mask: mask,
      left: CGFloat(left), right: CGFloat(right), full: CGFloat(full), empty: CGFloat(empty))
  }

  private static func filePath(_ value: String) -> String {
    value.hasPrefix("file://") ? (URL(string: value)?.path ?? value) : value
  }

  func hasKind(kind: String) throws -> Bool {
    PotionCanvasView.has(kind: kind)
  }

  func slosh(force: Double) throws {
    view.slosh(CGFloat(force))
  }
}
