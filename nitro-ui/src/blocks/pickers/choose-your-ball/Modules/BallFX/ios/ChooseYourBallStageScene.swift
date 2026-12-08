import Combine
import ImageIO
import Foundation
import RealityKit
import UIKit
import simd

@MainActor
final class ChooseYourBallStageScene {
    typealias Contract = ChooseYourBallStageContract

    var reduceMotion = false

    private var offset: Double = 3
    private var tilt: Double = 0
    private weak var view: ARView?
    private let camera = PerspectiveCamera()
    private let turntable = Entity()
    private let rim = PointLight()
    private let rimBack = PointLight()
    private var parts: [Contract.Part: ModelEntity] = [:]
    private var paints: [ChooseYourBallID: TextureResource] = [:]
    private var upperMaterial = PhysicallyBasedMaterial()
    private var wanted: ChooseYourBallID?
    private var shown: ChooseYourBallID?
    private var loading: AnyCancellable?

    func setPose(offset: Double, tilt: Double, ball: ChooseYourBallID, reducedMotion: Bool) {
        self.offset = offset
        self.tilt = tilt
        reduceMotion = reducedMotion
        show(ball)
        frame()
    }

    func makeView() -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(.clear)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.renderOptions = [
            .disableMotionBlur, .disableDepthOfField, .disableCameraGrain, .disableGroundingShadows,
            .disablePersonOcclusion, .disableFaceMesh, .disableAREnvironmentLighting,
        ]
        view.alpha = 0
        self.view = view

        let anchor = AnchorEntity(world: .zero)
        view.scene.addAnchor(anchor)

        camera.camera.fieldOfViewInDegrees = Contract.cameraFieldOfView
        camera.camera.near = Contract.cameraNear
        camera.camera.far = Contract.cameraFar
        anchor.addChild(camera)

        let key = DirectionalLight()
        key.light.color = .white
        key.light.intensity = Contract.keyLux
        key.look(at: .zero, from: Contract.keyPosition, relativeTo: nil)
        anchor.addChild(key)

        let fill = DirectionalLight()
        fill.light.color = ChooseYourBallRGB(hex: Contract.fillColor).uiColor
        fill.light.intensity = Contract.fillLux
        fill.look(at: .zero, from: Contract.fillPosition, relativeTo: nil)
        anchor.addChild(fill)

        rim.position = Contract.rimPosition
        rim.light.intensity = Contract.rimLumens
        rim.light.attenuationRadius = Contract.rimFalloffRadius
        anchor.addChild(rim)

        rimBack.position = Contract.rimBackPosition
        rimBack.light.intensity = Contract.rimBackLumens
        rimBack.light.attenuationRadius = Contract.rimFalloffRadius
        anchor.addChild(rimBack)

        anchor.addChild(turntable)

        frame()
        load()
        return view
    }

    func tearDown() {
        loading = nil
    }

    func show(_ ball: ChooseYourBallID) {
        wanted = ball
        guard ball != shown, let upper = parts[.upper], let paint = paints[ball] else { return }
        shown = ball

        var material = upperMaterial
        material.baseColor = .init(tint: .white, texture: .init(paint))
        upper.model?.materials = [material]

        let visible = Contract.marks(for: ball)
        for (part, entity) in parts where Contract.markPaint[part] != nil {
            entity.isEnabled = visible.contains(part)
        }

        let aura = ChooseYourBallRGB(hex: ball.spec.fx.aura).uiColor
        rim.light.color = aura
        rimBack.light.color = aura
    }


    private func frame() {
        let turn = offset - offset.rounded(.down)
        turntable.orientation = simd_quatf(angle: Float(-turn * 2 * .pi), axis: [0, 1, 0])

        let position = Contract.cameraPosition(tilt: reduceMotion ? 0 : Float(tilt))
        camera.look(at: .zero, from: position, relativeTo: nil)
    }


    private func load() {
        let bundle = Bundle.module
        guard
            let modelURL = bundle.url(forResource: "choose-your-ball", withExtension: "usdz"),
            let rampURL = bundle.url(forResource: "choose-your-ball-occlusion-ramp", withExtension: "png")
        else { return }

        let model = Entity.loadAsync(contentsOf: modelURL)
        let room = Self.room(in: bundle)
        let ramp = TextureResource.loadAsync(contentsOf: rampURL, options: .init(semantic: .raw))
        let paints = Publishers.MergeMany(
            ChooseYourBallID.allCases.compactMap { ball in
                bundle.url(forResource: "choose-your-ball-shell-\(ball.rawValue)", withExtension: "png").map { url in
                    TextureResource.loadAsync(contentsOf: url, options: .init(semantic: .color)).map { (ball, $0) }
                }
            }
        ).collect()

        loading = Publishers.Zip4(model, room, ramp, paints)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { _ in },
                receiveValue: { [weak self] model, room, ramp, paints in
                    self?.assemble(model: model, room: room, ramp: ramp, paints: paints)
                }
            )
    }

    /// SwiftPM copies the skybox folder's HDR instead of compiling it the way an app target does,
    /// so the room light is built from that HDR (iOS 18 and later; earlier systems try the name).
    private static func room(in bundle: Bundle) -> AnyPublisher<EnvironmentResource, Error> {
        if #available(iOS 18.0, *),
            let url = bundle.url(forResource: "choose-your-ball-warehouse", withExtension: "hdr"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let room = try? EnvironmentResource(equirectangular: image, withName: "choose-your-ball-warehouse")
        {
            return Just(room).setFailureType(to: Error.self).eraseToAnyPublisher()
        }
        return EnvironmentResource.loadAsync(named: "choose-your-ball-warehouse", in: bundle).eraseToAnyPublisher()
    }

    private func assemble(
        model: Entity, room: EnvironmentResource, ramp: TextureResource, paints: [(ChooseYourBallID, TextureResource)]
    ) {
        guard let view else { return }
        view.environment.lighting.resource = room
        view.environment.lighting.intensityExponent = Contract.environmentExponent
        self.paints = Dictionary(uniqueKeysWithValues: paints)

        for part in Contract.Part.allCases {
            parts[part] = model.findEntity(named: part.rawValue)?.chooseYourBallModel
        }

        upperMaterial = material(roughness: Contract.shellRoughness, metallic: Contract.shellMetallic)
        var occlusion = MaterialParameters.Texture(ramp)
        occlusion.uvIndex = 1
        upperMaterial.ambientOcclusion = .init(texture: occlusion)

        var hardware = material(roughness: Contract.shellRoughness, metallic: 0)
        hardware.baseColor = .init(tint: ChooseYourBallRGB(hex: Contract.hardwareLit).uiColor, texture: .init(ramp))
        hardware.emissiveColor = .init(color: .white, texture: .init(ramp))
        hardware.emissiveIntensity = Contract.hardwareGlow
        parts[.lower]?.model?.materials = [hardware]
        parts[.button]?.model?.materials = [hardware]

        var band = material(roughness: Contract.bandRoughness, metallic: 0)
        band.baseColor = .init(tint: .black)
        parts[.band]?.model?.materials = [band]

        for (part, paint) in Contract.markPaint {
            var mark = material(
                roughness: Contract.markRoughness,
                metallic: part == .markMasterEmblem ? 0 : Contract.markMetallic
            )
            mark.baseColor = .init(tint: ChooseYourBallRGB(hex: paint).uiColor, texture: .init(ramp))
            parts[part]?.model?.materials = [mark]
            parts[part]?.scale = SIMD3(repeating: Contract.markLift(part))
        }

        turntable.addChild(model)
        if let wanted { show(wanted) }
        UIView.animate(withDuration: 0.2) { view.alpha = 1 }
    }

    private func material(roughness: Float, metallic: Float) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        material.specular = .init(floatLiteral: Contract.specular)
        return material
    }
}

private extension Entity {
    var chooseYourBallModel: ModelEntity? {
        if let model = self as? ModelEntity { return model }
        for child in children {
            if let model = child.chooseYourBallModel { return model }
        }
        return nil
    }
}
