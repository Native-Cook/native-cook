internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridNativeBallTextView: HybridNativeBallTextViewSpec {
  typealias AllowedChildrenType = Never

  let label = UILabel()
  var view: UIView { label }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  var text: String = ""
  var fontSize: Double = 9
  var weight: Double = 900
  var kern: Double = 0
  var tabular: Bool = false
  var color: String = "#FFFFFF"

  func afterUpdate() throws {
    label.numberOfLines = 1
    label.lineBreakMode = .byClipping
    label.isUserInteractionEnabled = false
    label.attributedText = BallFont.text(text, size: fontSize, kern: kern, weight: weight, tabular: tabular, color: color)
  }
}

final class HybridBallTextMetrics: HybridBallTextMetricsSpec {
  func width(text: String, size: Double, kern: Double, weight: Double, tabular: Bool) throws -> Double {
    Double(ceil(BallFont.text(text, size: size, kern: kern, weight: weight, tabular: tabular, color: "#FFFFFF").size().width))
  }

  func fontScale() throws -> Double { Double(BallFont.scale()) }
}
