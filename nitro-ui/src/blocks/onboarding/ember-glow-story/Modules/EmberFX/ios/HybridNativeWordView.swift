internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// Three copies of one word on top of each other: plain, lit, and lit with a halo.
final class WordStackView: UIView {
  let plain = UILabel()
  let lit = UILabel()
  let halo = UILabel()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    clipsToBounds = false
    for label in [plain, lit, halo] {
      label.numberOfLines = 1
      label.lineBreakMode = .byClipping
      label.backgroundColor = .clear
      // The story's touch surface reads the whole sentence; single words would repeat it.
      label.isAccessibilityElement = false
      addSubview(label)
    }
    lit.alpha = 0
    halo.alpha = 0
  }

  required init?(coder: NSCoder) { nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    // A label centres one line in its height, as React Native centres it in its line height.
    for label in [plain, lit, halo] { label.frame = bounds }
  }
}

final class HybridNativeWordView: HybridNativeWordViewSpec {
  typealias AllowedChildrenType = Never

  let stack = WordStackView(frame: .zero)
  var view: UIView { stack }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var text: String = "" { didSet { if text != oldValue { needsText = true } } }
  var fontSize: Double = 17 { didSet { if fontSize != oldValue { needsText = true } } }
  var italic: Bool = false { didSet { if italic != oldValue { needsText = true } } }
  var kern: Double = 0 { didSet { if kern != oldValue { needsText = true } } }
  var color: String = "#FFFFFF" { didSet { if color != oldValue { needsText = true } } }
  var litColor: String = "#FFFFFF" { didSet { if litColor != oldValue { needsText = true } } }
  var haloColor: String = "#FFFFFF" { didSet { if haloColor != oldValue { needsText = true } } }
  var haloRadius: Double = 0 { didSet { if haloRadius != oldValue { needsText = true } } }
  var lit: Double = 0 {
    didSet {
      guard lit != oldValue else { return }
      stack.lit.alpha = CGFloat(lit)
    }
  }
  var flash: Double = 0 {
    didSet {
      guard flash != oldValue else { return }
      stack.halo.alpha = CGFloat(flash)
    }
  }

  private var needsText = true

  func afterUpdate() throws {
    guard needsText else { return }
    needsText = false
    let size = CGFloat(fontSize)
    stack.plain.attributedText = WordFont.attributed(text, size: size, italic: italic, kern: CGFloat(kern), color: WordFont.color(color))
    let litText = WordFont.attributed(text, size: size, italic: italic, kern: CGFloat(kern), color: WordFont.color(litColor))
    stack.lit.attributedText = litText
    // The halo is a text shadow, like React Native's textShadowRadius (an NSShadow blur radius).
    let halo = NSMutableAttributedString(attributedString: litText)
    let shadow = NSShadow()
    shadow.shadowColor = WordFont.color(haloColor)
    shadow.shadowBlurRadius = CGFloat(haloRadius)
    shadow.shadowOffset = .zero
    halo.addAttribute(.shadow, value: shadow, range: NSRange(location: 0, length: halo.length))
    stack.halo.attributedText = halo
    stack.setNeedsLayout()
  }
}
