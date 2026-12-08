internal import NitroModules
internal import NitroUIRenderer
internal import RealityKit
internal import UIKit

final class HybridNativeBallStageView: HybridNativeBallStageViewSpec {
  typealias AllowedChildrenType = Never

  private let scene = MainActor.assumeIsolated { ChooseYourBallStageScene() }
  lazy var view: UIView = MainActor.assumeIsolated { scene.makeView() }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  func setPose(offset: Double, tilt: Double, variant: String, reducedMotion: Bool) throws {
    guard let ball = ChooseYourBallID(rawValue: variant) else { return }
    MainActor.assumeIsolated {
      scene.setPose(offset: offset, tilt: tilt, ball: ball, reducedMotion: reducedMotion)
    }
  }

}
