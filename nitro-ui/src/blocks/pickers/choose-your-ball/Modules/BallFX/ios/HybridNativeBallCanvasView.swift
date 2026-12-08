internal import BallFXRender
internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// JavaScript sends one scene per frame; the canvas owns the glyph reconciliation.
final class HybridNativeBallCanvasView: HybridNativeBallCanvasViewSpec {
  typealias AllowedChildrenType = Never

  let view = BallCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setScene(values: [Double]) throws {
    values.withUnsafeBufferPointer { buffer in
      guard let base = buffer.baseAddress else { return }
      view.setScene(base, count: buffer.count)
    }
  }

  func setWordmark(hero: String, tail: String) throws {
    view.setWordmarkHero(hero, tail: tail)
  }

  func setPalette(colors: [String]) throws {
    view.setPalette(colors)
  }

  func setBalls(data: [String]) throws {
    view.setBalls(data)
  }
}
