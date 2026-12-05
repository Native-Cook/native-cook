internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

/// Hosts the frame-rate HUD as a renderer view.
final class HybridNativeFpsView: HybridNativeFpsViewSpec {
  typealias AllowedChildrenType = Never

  let view = FpsCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var jsFps: Double = 0 { didSet { view.jsFps = CGFloat(jsFps) } }
}
