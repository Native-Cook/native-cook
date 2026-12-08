internal import UIKit

/// The story's type: the system font's bold, upright or italic.
enum WordFont {
  static func make(size: CGFloat, italic: Bool) -> UIFont {
    let bold = UIFont.systemFont(ofSize: size, weight: .bold)
    guard italic, let descriptor = bold.fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]) else {
      return bold
    }
    return UIFont(descriptor: descriptor, size: size)
  }

  static func color(_ hex: String, fallback: UIColor = .white) -> UIColor {
    var s = hex.trimmingCharacters(in: .whitespaces)
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6 || s.count == 8, var value = UInt64(s, radix: 16) else { return fallback }
    var alpha: CGFloat = 1
    if s.count == 8 {
      alpha = CGFloat(value & 0xFF) / 255
      value >>= 8
    }
    return UIColor(
      red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255, alpha: alpha)
  }

  static func attributed(_ text: String, size: CGFloat, italic: Bool, kern: CGFloat, color: UIColor) -> NSAttributedString {
    NSAttributedString(
      string: text,
      attributes: [.font: make(size: size, italic: italic), .kern: kern, .foregroundColor: color])
  }
}
