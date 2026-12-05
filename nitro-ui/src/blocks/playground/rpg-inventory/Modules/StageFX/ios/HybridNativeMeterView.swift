internal import NitroModules
internal import NitroUIRenderer
internal import StageFXRender
internal import UIKit

final class HybridNativeMeterView: HybridNativeMeterViewSpec {
  typealias AllowedChildrenType = Never

  let view = MeterCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var value: Double = 0 { didSet { view.value = CGFloat(value) } }
  var tint: String = "#1E8FFF" { didSet { view.tint = tint } }
  var tintEnd: String = "#7FD8FF" { didSet { view.tintEnd = tintEnd } }
  var track: String = "#081723" { didSet { view.track = track } }

  func pulse() throws {
    view.pulse()
  }
}
