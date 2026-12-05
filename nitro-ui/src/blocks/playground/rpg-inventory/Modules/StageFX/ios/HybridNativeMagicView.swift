internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

final class HybridNativeMagicView: HybridNativeMagicViewSpec {
  typealias AllowedChildrenType = Never

  let view = MagicCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var intensity: Double = 0 { didSet { view.intensity = CGFloat(intensity) } }
  var tint: String = "#49C4FF" { didSet { view.tint = tint } }
  var originX: Double = 0.5 { didSet { view.originX = CGFloat(originX) } }
  var originY: Double = 0.3 { didSet { view.originY = CGFloat(originY) } }
  var reach: Double = 180 { didSet { view.reach = CGFloat(reach) } }
  var rays: Double = 1 { didSet { view.rays = CGFloat(rays) } }
  var sparkle: Double = 1 { didSet { view.sparkle = CGFloat(sparkle) } }
  var dust: Double = 0 { didSet { view.dust = CGFloat(dust) } }

  func burst() throws {
    view.burst()
  }

  func burstAt(x: Double, y: Double, power: Double) throws {
    view.burst(x: CGFloat(x), y: CGFloat(y), power: CGFloat(power))
  }
}
