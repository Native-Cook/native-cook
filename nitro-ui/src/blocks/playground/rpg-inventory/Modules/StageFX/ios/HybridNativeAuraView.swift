internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

/// Hosts a tgfx runtime-shader surface as a renderer view.
final class HybridNativeAuraView: HybridNativeAuraViewSpec {
  typealias AllowedChildrenType = Never

  let view = AuraCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var mode: Double = 0 { didSet { view.mode = Int(mode) } }
  var tint: String = "#2EA8FF" { didSet { view.tint = tint } }
  var tintEnd: String = "" { didSet { view.tintEnd = tintEnd } }
  var intensity: Double = 1 { didSet { view.intensity = CGFloat(intensity) } }
  var radius: Double = 0 { didSet { view.radius = CGFloat(radius) } }
  var speed: Double = 1 { didSet { view.speed = CGFloat(speed) } }
  var period: Double = 3.5 { didSet { view.period = CGFloat(period) } }
  var seed: Double = 0 { didSet { view.seed = CGFloat(seed) } }
  var active: Bool = true { didSet { view.active = active } }

  func flare() throws {
    view.flare()
  }
}
