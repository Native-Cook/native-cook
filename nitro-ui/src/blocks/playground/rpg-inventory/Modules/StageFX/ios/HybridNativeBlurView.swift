internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// A backdrop blur whose radius eases continuously. UIKit has no public blur radius, so
/// the effect is assigned inside a paused property animator and scrubbed.
final class BlurHostView: UIView {
  private let effectView = UIVisualEffectView(effect: nil)
  private var animator: UIViewPropertyAnimator?
  private var link: CADisplayLink?
  private var current: CGFloat = 0
  private var last: CFTimeInterval = 0

  var target: CGFloat = 0 {
    didSet { resume() }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    effectView.frame = bounds
    effectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(effectView)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      makeAnimator()
      resume()
    } else {
      link?.invalidate()
      link = nil
      animator?.stopAnimation(true)
      animator = nil
      effectView.effect = nil
    }
  }

  private func makeAnimator() {
    guard animator == nil else { return }
    effectView.effect = nil
    let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
      self?.effectView.effect = UIBlurEffect(style: .dark)
    }
    animator.pausesOnCompletion = true
    animator.fractionComplete = current
    self.animator = animator
  }

  private func resume() {
    guard window != nil else { return }
    if link == nil {
      let link = CADisplayLink(target: WeakTarget(self), selector: #selector(WeakTarget.tick(_:)))
      link.add(to: .main, forMode: .common)
      self.link = link
    }
    last = 0
    link?.isPaused = false
  }

  fileprivate func tick(_ link: CADisplayLink) {
    let dt = last > 0 ? min(link.timestamp - last, 1.0 / 24) : 1.0 / 60
    last = link.timestamp
    let rate: CGFloat = target > current ? 5.5 : 7
    current = target + (current - target) * CGFloat(exp(-Double(rate) * dt))
    if abs(current - target) < 0.002 {
      current = target
      link.isPaused = true
    }
    animator?.fractionComplete = max(0.001, min(current, 0.999))
    effectView.isHidden = current < 0.002
  }
}

private final class WeakTarget: NSObject {
  weak var host: BlurHostView?
  init(_ host: BlurHostView) { self.host = host }
  @objc func tick(_ link: CADisplayLink) {
    if let host { host.tick(link) } else { link.invalidate() }
  }
}

final class HybridNativeBlurView: HybridNativeBlurViewSpec {
  typealias AllowedChildrenType = Never

  let view = BlurHostView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var amount: Double = 0 { didSet { view.target = CGFloat(amount) } }
}
