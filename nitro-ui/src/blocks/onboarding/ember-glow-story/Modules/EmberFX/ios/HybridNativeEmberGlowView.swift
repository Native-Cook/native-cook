internal import EmberFXRender
internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// Hosts the tgfx glow as a renderer view. JavaScript sends one pose a frame.
final class HybridNativeEmberGlowView: HybridNativeEmberGlowViewSpec {
  typealias AllowedChildrenType = Never

  let view = EmberGlowCanvasView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setGlow(
    index: Double, tint: [String], stops: [Double], hot: [String], hotStops: [Double], rx: Double, ry: Double
  ) throws {
    view.setGlow(
      Int(index), tint: tint, stops: stops.map { NSNumber(value: $0) }, hot: hot,
      hotStops: hotStops.map { NSNumber(value: $0) }, rx: CGFloat(rx), ry: CGFloat(ry))
  }

  func setSpot(hot: [String], hotStops: [Double], rx: Double, ry: Double) throws {
    view.setSpotHot(hot, hotStops: hotStops.map { NSNumber(value: $0) }, rx: CGFloat(rx), ry: CGFloat(ry))
  }

  func setPose(values: [Double]) throws {
    values.withUnsafeBufferPointer { buffer in
      guard let base = buffer.baseAddress else { return }
      view.setPose(base, count: buffer.count)
    }
  }
}
