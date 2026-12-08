internal import NitroModules
internal import UIKit

final class HybridTextMetrics: HybridTextMetricsSpec {
  func width(text: String, fontSize: Double, italic: Bool, kern: Double) throws -> Double {
    let string = WordFont.attributed(text, size: CGFloat(fontSize), italic: italic, kern: CGFloat(kern), color: .white)
    return Double(ceil(string.size().width))
  }
}
