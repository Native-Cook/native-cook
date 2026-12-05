internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

final class HybridNativeNotchView: HybridNativeNotchViewSpec {
  typealias AllowedChildrenType = Never

  let view = NotchCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var shape: Double = 0 { didSet { view.shape = Int(shape) } }
  var notchWidth: Double = 150 { didSet { view.notchWidth = CGFloat(notchWidth) } }
  var notchDepth: Double = 30 { didSet { view.notchDepth = CGFloat(notchDepth) } }
  var center: Double = -1 { didSet { view.tabCenter = CGFloat(center) } }
  var edge: Double = 20 { didSet { view.edge = CGFloat(edge) } }
  var radius: Double = 22 { didSet { view.radius = CGFloat(radius) } }
  var glow: Double = 0.6 { didSet { view.glow = CGFloat(glow) } }
  var shimmer: Bool = false { didSet { view.shimmer = shimmer } }
  var tint: String = "#2EA8FF" { didSet { view.tint = tint } }
  var fillTop: String = "" { didSet { view.fillTop = fillTop } }
  var fillBottom: String = "" { didSet { view.fillBottom = fillBottom } }
  var stroke: String = "" { didSet { view.stroke = stroke } }
}
