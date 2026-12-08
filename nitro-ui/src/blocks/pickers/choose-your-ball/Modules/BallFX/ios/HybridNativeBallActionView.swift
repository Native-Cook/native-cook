internal import Combine
internal import NitroModules
internal import NitroUIRenderer
internal import SwiftUI
internal import UIKit

private final class BallActionState: ObservableObject {
  @Published var text = "EQUIP DUSK BALL"
  @Published var token = 3.0
  @Published var reducedMotion = false
}

private struct BallActionLabel: SwiftUI.View {
  @ObservedObject var state: BallActionState

  var body: some SwiftUI.View {
    HStack(spacing: 10) {
      SwiftUI.Text("→").font(.system(size: 16 * BallFont.scale(), weight: .black))
      SwiftUI.Text(state.text)
        .font(.system(size: 12, weight: .black))
        .kerning(0.55)
        .contentTransition(.numericText())
        .animation(state.reducedMotion ? nil : .spring(response: 0.4, dampingFraction: 0.6), value: state.token)
    }
    .foregroundStyle(Color(red: 7 / 255, green: 16 / 255, blue: 21 / 255))
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(false)
  }
}

final class HybridNativeBallActionView: HybridNativeBallActionViewSpec {
  typealias AllowedChildrenType = Never

  private let state = BallActionState()
  private lazy var host = UIHostingController(rootView: BallActionLabel(state: state))
  lazy var view: UIView = {
    host.view.backgroundColor = .clear
    host.view.isUserInteractionEnabled = false
    if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
    return host.view
  }()
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setLabel(text: String, token: Double, reducedMotion: Bool) throws {
    state.reducedMotion = reducedMotion
    state.text = text
    state.token = token
  }
}
