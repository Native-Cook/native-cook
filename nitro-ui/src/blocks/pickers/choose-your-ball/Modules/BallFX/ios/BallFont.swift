internal import UIKit

enum BallFont {
  static func scale() -> CGFloat {
    min(1.6, UIFontMetrics.default.scaledValue(for: 12) / 12)
  }

  static func make(_ size: Double, _ weight: Double, _ tabular: Bool) -> UIFont {
    let value: UIFont.Weight = weight >= 900 ? .black : weight >= 800 ? .heavy : .bold
    let size = CGFloat(size) * scale()
    return tabular ? .monospacedDigitSystemFont(ofSize: size, weight: value) : .systemFont(ofSize: size, weight: value)
  }

  static func color(_ hex: String) -> UIColor {
    let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
    guard var value = UInt64(s, radix: 16) else { return .white }
    let alpha: CGFloat = s.count == 8 ? CGFloat(value & 255) / 255 : 1
    if s.count == 8 { value >>= 8 }
    return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                   green: CGFloat((value >> 8) & 255) / 255,
                   blue: CGFloat(value & 255) / 255, alpha: alpha)
  }

  static func text(_ text: String, size: Double, kern: Double, weight: Double, tabular: Bool, color: String) -> NSAttributedString {
    NSAttributedString(string: text, attributes: [
      .font: make(size, weight, tabular), .kern: kern * Double(scale()), .foregroundColor: self.color(color),
    ])
  }
}
