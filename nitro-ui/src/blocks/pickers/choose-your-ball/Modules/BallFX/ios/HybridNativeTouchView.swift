internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

private final class BallAccessibilityElement: UIAccessibilityElement {
  var activate: (() -> Void)?
  var adjust: ((Double) -> Void)?
  override func accessibilityActivate() -> Bool { activate?(); return true }
  override func accessibilityIncrement() { adjust?(6) }
  override func accessibilityDecrement() { adjust?(7) }
}

/// Reports the first finger's touches with their position in the view.
final class TouchReportingView: UIView {
  var report: ((Double, CGPoint) -> Void)?
  private weak var finger: UITouch?
  private var controls: [BallAccessibilityElement] = []

  func setControls(labels: [String], offset: Double, stripTop: Double, actionTop: Double, actionHeight: Double, currentLabel: String) {
    if controls.count != labels.count + 2 {
      controls = (0..<(labels.count + 2)).map { _ in BallAccessibilityElement(accessibilityContainer: self) }
    }
    let stage = controls[0]
    stage.accessibilityLabel = currentLabel
    stage.accessibilityHint = "Swipe up or down to choose a ball. Drag vertically to look over it."
    stage.accessibilityTraits = .adjustable
    stage.accessibilityFrameInContainerSpace = CGRect(x: 0, y: 80, width: bounds.width, height: max(0, actionTop - 100))
    stage.adjust = { [weak self] phase in self?.report?(phase, .zero) }
    let action = controls[1]
    action.accessibilityLabel = "EQUIP \(currentLabel.uppercased())"
    action.accessibilityTraits = .button
    action.accessibilityFrameInContainerSpace = CGRect(x: 18, y: actionTop, width: max(0, bounds.width - 36), height: actionHeight)
    action.activate = { [weak self] in self?.report?(4, .zero) }
    var visible: [(Double, BallAccessibilityElement)] = []
    let total = Double(labels.count)
    guard total > 0 else { accessibilityElements = [stage, action]; return }
    for (index, label) in labels.enumerated() {
      var delta = (Double(index) - offset).truncatingRemainder(dividingBy: total)
      if delta < 0 { delta += total }
      if delta >= total / 2 { delta -= total }
      guard abs(delta) < 3 else { continue }
      let element = controls[index + 2]
      element.accessibilityLabel = label
      element.accessibilityTraits = abs(delta) < 0.5 ? [.button, .selected] : .button
      let size = 26 + 10 * max(0, 1 - abs(delta))
      element.accessibilityFrameInContainerSpace = CGRect(x: Double(bounds.midX) + delta * 40 - size / 2 - 10, y: stripTop + 18 - size / 2 - 10, width: size + 20, height: size + 20)
      element.activate = { [weak self] in self?.report?(5, CGPoint(x: Double(index), y: 0)) }
      visible.append((delta, element))
    }
    accessibilityElements = [stage, action] + visible.sorted { $0.0 < $1.0 }.map { $0.1 }
  }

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

  override func accessibilityActivate() -> Bool {
    report?(4, CGPoint(x: bounds.midX, y: bounds.midY))
    return true
  }
}

final class HybridNativeTouchView: HybridNativeTouchViewSpec {
  typealias AllowedChildrenType = Never

  let surface = TouchReportingView(frame: .zero)
  var view: UIView { surface }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setControls(labels: [String], offset: Double, stripTop: Double, actionTop: Double, actionHeight: Double, currentLabel: String) throws {
    surface.setControls(labels: labels, offset: offset, stripTop: stripTop, actionTop: actionTop, actionHeight: actionHeight, currentLabel: currentLabel)
  }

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
      surface.accessibilityTraits = .button
    }
  }
}
