internal import NitroModules
internal import NitroUIRenderer
internal import PickleFXRender
internal import UIKit

/// Hosts the tgfx pickle pages as a renderer view. JavaScript sends one scene a frame.
final class HybridNativePickleWipeView: HybridNativePickleWipeViewSpec {
  typealias AllowedChildrenType = Never

  let view = PickleWipeCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setImages(jars: [String], foods: [String]) throws {
    view.setJarPaths(jars, foodPaths: foods)
  }

  func setInsets(top: Double, bottom: Double) throws {
    view.setInsetsTop(top, bottom: bottom)
  }

  func setScene(values: [Double]) throws {
    values.withUnsafeBufferPointer { buffer in
      guard let base = buffer.baseAddress else { return }
      view.setScene(base, count: buffer.count)
    }
  }
}
