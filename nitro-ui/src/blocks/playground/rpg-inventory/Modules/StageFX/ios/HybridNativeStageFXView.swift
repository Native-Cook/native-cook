internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

/// Hosts the tgfx canvas as a renderer view. Props forward to native targets;
/// the canvas animates toward them on its own display link.
final class HybridNativeStageFXView: HybridNativeStageFXViewSpec {
  typealias AllowedChildrenType = Never

  let view = StageFXCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var lights: Double = 0 { didSet { view.lights = CGFloat(lights) } }
  var originX: Double = 0 { didSet { view.originX = CGFloat(originX) } }
  var originY: Double = 0 { didSet { view.originY = CGFloat(originY) } }
  var reach: Double = 300 { didSet { view.reach = CGFloat(reach) } }
  var aimX: Double = 0 { didSet { view.aimX = CGFloat(aimX) } }
  var aimY: Double = 0 { didSet { view.aimY = CGFloat(aimY) } }
  var aim: Double = 0 { didSet { view.aim = CGFloat(aim) } }

  func pulse(x: Double, y: Double) throws {
    view.pulse(x: CGFloat(x), y: CGFloat(y))
  }

  func burst(x: Double, y: Double) throws {
    view.burst(x: CGFloat(x), y: CGFloat(y))
  }
}
