internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// Reports the first finger's touches with their position in the view.
final class TouchReportingView: UIView {
  var report: ((Double, CGPoint) -> Void)?
  private weak var finger: UITouch?

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isMultipleTouchEnabled = false
  }

  required init?(coder: NSCoder) { nil }

  private func send(_ phase: Double, _ touches: Set<UITouch>) {
    guard let touch = touches.first(where: { $0 === finger }) else { return }
    report?(phase, touch.location(in: self))
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard finger == nil, let touch = touches.first else { return }
    finger = touch
    send(0, touches)
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    send(1, touches)
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    send(2, touches)
    if touches.contains(where: { $0 === finger }) { finger = nil }
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    send(3, touches)
    if touches.contains(where: { $0 === finger }) { finger = nil }
  }

  override func accessibilityIncrement() {
    report?(5, CGPoint(x: bounds.midX, y: bounds.midY))
  }

  override func accessibilityDecrement() {
    report?(6, CGPoint(x: bounds.midX, y: bounds.midY))
  }
}

final class HybridNativeTouchView: HybridNativeTouchViewSpec {
  typealias AllowedChildrenType = Never

  let surface = TouchReportingView(frame: .zero)
  var view: UIView { surface }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var onTouch: (any Callback<(Double, Double, Double), Void>)? {
    didSet {
      surface.report = { [weak self] phase, point in
        try? self?.onTouch?.callSync((phase, Double(point.x), Double(point.y)))
      }
    }
  }

  var accessibilityText: String = "" {
    didSet {
      surface.isAccessibilityElement = !accessibilityText.isEmpty
      surface.accessibilityLabel = accessibilityText
      surface.accessibilityTraits = .adjustable
    }
  }

  var accessibilityHintText: String = "" {
    didSet { surface.accessibilityHint = accessibilityHintText.isEmpty ? nil : accessibilityHintText }
  }
}
