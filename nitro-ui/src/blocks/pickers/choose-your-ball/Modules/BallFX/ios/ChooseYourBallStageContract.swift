import simd


enum ChooseYourBallStageContract {

    static let cameraDistance: Float = 5.9
    static let cameraFieldOfView: Float = 26
    static let cameraNear: Float = 0.1
    static let cameraFar: Float = 100
    static let cameraTiltDegrees: Float = 25

    static func cameraPosition(tilt: Float) -> SIMD3<Float> {
        let angle = max(-1, min(1, tilt)) * cameraTiltDegrees * .pi / 180
        return [0, sin(angle) * cameraDistance, cos(angle) * cameraDistance]
    }


    enum Part: String, CaseIterable {
        case upper = "shell_upper"
        case lower = "shell_lower"
        case band
        case button
        case markGreat = "mark_great"
        case markUltra = "mark_ultra"
        case markMasterPatch = "mark_master_patch"
        case markMasterEmblem = "mark_master_emblem"
    }

    static let markPaint: [Part: UInt32] = [
        .markGreat: 0x670C16,
        .markMasterEmblem: 0xF2F2F0,
        .markMasterPatch: 0xBE1D78,
        .markUltra: 0x9E9426,
    ]

    static func marks(for ball: ChooseYourBallID) -> [Part] {
        switch ball {
        case .great: [.markGreat]
        case .master: [.markMasterPatch, .markMasterEmblem]
        case .ultra: [.markUltra]
        default: []
        }
    }

    static func markLift(_ part: Part) -> Float {
        part == .markMasterEmblem ? 1.02 : 1.006
    }


    static let environmentExponent: Float = 1
    static let specular: Float = 0.25

    private static let lightScale: Float = 0.03

    static let keyPosition: SIMD3<Float> = [-2.4, 3.2, 3.4]
    static let keyLux: Float = 22_000 * lightScale
    static let fillPosition: SIMD3<Float> = [2.6, -1.4, 1.8]
    static let fillLux: Float = 3_500 * lightScale
    static let fillColor: UInt32 = 0x8FA6C4
    static let rimPosition: SIMD3<Float> = [2.1, -0.9, -1.7]
    static let rimLumens: Float = 9_000 * lightScale
    static let rimBackPosition: SIMD3<Float> = [-2.1, 0.7, -1.8]
    static let rimBackLumens: Float = 5_500 * lightScale
    static let rimFalloffRadius: Float = 14


    static let shellRoughness: Float = 0.05
    static let bandRoughness: Float = 0.14
    static let markRoughness: Float = 0.1
    static let shellMetallic: Float = 0.1
    static let markMetallic: Float = 0.07

    static let hardwareLit: UInt32 = 0xAAAAAA
    static let hardwareGlow: Float = 0.55
}
