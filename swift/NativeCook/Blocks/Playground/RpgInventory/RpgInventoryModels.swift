import SwiftUI
import UIKit
import CoreText

// Original data and 402 pt layout from NitroUI RPG Inventory (MIT, Trần Đình Huy).
struct RpgInventoryPotion: Identifiable {
    let id, name, bottle, tint, base, effect, desc: String
    let qty, attack, defense, magic: Int
    var level: Double { 0.22 + 0.78 * Double(qty) / 6 }
    var cavityTop: Double { ["round":0.4315,"hex":0.4106,"cone":0.3802,"drop":0.3698,"onion":0.3851][bottle] ?? 0.4 }
    var meta: SIMD4<Float> {
        switch bottle {
        case "hex": SIMD4(0.1988, 0.8012, 0.5409, 0.9087)
        case "cone": SIMD4(0.1765, 0.8235, 0.5584, 0.9087)
        case "drop": SIMD4(0.3055, 0.6945, 0.4650, 0.9087)
        case "onion": SIMD4(0.2471, 0.7529, 0.5292, 0.9087)
        default: SIMD4(0.1629, 0.8371, 0.5409, 0.9087)
        }
    }
    static let all: [Self] = [
        .init(id: "life", name: "Life Potion", bottle: "round", tint: "FF4062", base: "B3102E", effect: "Restores 50 HP", desc: "Sweet and quick.\nCloses fresh wounds.", qty: 3, attack: 1, defense: 3, magic: 5),
        .init(id: "mana", name: "Mana Elixir", bottle: "hex", tint: "6BFF8E", base: "0EA845", effect: "Restores 40 MP", desc: "Moss and moonwater.\nClears the mind.", qty: 4, attack: 1, defense: 1, magic: 6),
        .init(id: "clarity", name: "Elixir of Clarity", bottle: "cone", tint: "5CC0FF", base: "6B3DFF", effect: "Boosts magic by +5 for 1 round", desc: "Sharpens focus until the next turn.", qty: 4, attack: 2, defense: 1, magic: 5),
        .init(id: "phoenix", name: "Phoenix Draught", bottle: "drop", tint: "FFD45C", base: "FF5A1F", effect: "Revives with 30 HP", desc: "Ember-bright and fierce.\nRise once more.", qty: 3, attack: 4, defense: 2, magic: 2),
        .init(id: "heart", name: "Heartbloom Tonic", bottle: "onion", tint: "FF6FE0", base: "A21EFF", effect: "Restores 80 HP over time", desc: "Petals steeped at dusk.\nMends deeply.", qty: 3, attack: 1, defense: 4, magic: 3)
    ]
    static func named(_ id: String?) -> Self? { all.first { $0.id == id } }
}

enum RpgInventoryStyle {
    static let text = color("EAF6FF"), muted = color("8FAEC4"), azure = color("2EA8FF"), gold = color("F6C453")
    static func color(_ hex: String) -> Color {
        let n = UInt32(hex, radix: 16) ?? 0
        return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255, blue: Double(n & 255) / 255)
    }
    static func gradient(_ hex: String...) -> LinearGradient { LinearGradient(colors: hex.map(color), startPoint: .top, endPoint: .bottom) }
    static let registered: Void = {
        for name in ["display-450", "display-700", "icons"] {
            if let url = Bundle.main.url(forResource: "RpgInventory-" + name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()
    static func font(_ size: CGFloat, bold: Bool = false) -> Font {
        _ = registered
        return .custom(bold ? "TixoraSans700" : "TixoraSans450", size: size)
    }
    static func asset(_ name: String) -> Image {
        if let image = UIImage(named: "RpgInventory-" + name) { return Image(uiImage: image) }
        return Image("RpgInventory-" + name)
    }
}

struct RpgInventoryLabel: View {
    let text: String
    var size: CGFloat = 15
    var bold = false
    var color = RpgInventoryStyle.text
    var body: some View { Text(text).font(RpgInventoryStyle.font(size, bold: bold)).foregroundStyle(color) }
}

struct RpgInventoryBottle: View {
    let potion: RpgInventoryPotion
    var impulse: Date = .distantPast
    var force: Double = 2.6
    var velocity: Double = 0
    var live = true
    @Environment(\.accessibilityReduceMotion) private var calm
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: 1 / 60, paused: calm || !live)) { clock in
                let t = calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 16)
                let age = max(0, clock.date.timeIntervalSince(impulse))
                // Closed form of the original 1.45 Hz damped pendulum, plus two long surface modes.
                let kick = calm ? 0 : force * exp(-1.002 * age) * sin(9.055 * age) / 9.055
                let tilt = min(0.62, max(-0.62, kick + velocity * 0.00016))
                let agitation = calm ? 0 : force * exp(-1.6 * age) * sin(7.2 * age)
                let h = min(g.size.height, g.size.width * 768 / 640) * 0.9
                let w = h * 640 / 768
                ZStack {
                    Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryAura(.float2(g.size),.float(t),.color(RpgInventoryStyle.color(potion.tint)),.color(RpgInventoryStyle.color(potion.base)),.float4(potion.meta.x,potion.meta.y,potion.meta.z,potion.meta.w)))
                    RpgInventoryStyle.asset(potion.bottle + "-mask.png").resizable()
                        .layerEffect(ShaderLibrary.rpgInventoryPotion(.float2(w,h), .float(t), .color(RpgInventoryStyle.color(potion.tint)), .color(RpgInventoryStyle.color(potion.base)), .float4(potion.meta.x,potion.meta.y,potion.meta.z,potion.meta.w), .float(potion.level), .float(tilt), .float(agitation), .float(Double(potion.attack) * 0.17), .float(potion.cavityTop * 768), .floatArray(RpgInventorySurface.heights(potion:potion.id,force:force,age:age,calm:calm))), maxSampleOffset: CGSize(width: w, height: h))
                        .frame(width: w, height: h)
                    RpgInventoryStyle.asset(potion.bottle + "-glass.png").resizable().frame(width: w, height: h)
                }.frame(width: g.size.width, height: g.size.height)
            }
        }.accessibilityLabel(potion.name)
    }
}

/// The original concave shoulders and slanted sides, translated from NotchCanvasView.
struct RpgInventoryNotch: Shape {
    var width: CGFloat = 150
    var depth: CGFloat = 23
    var radius: CGFloat = 18
    var center: CGFloat? = nil
    var hanging = false
    var edgeOverride: CGFloat? = nil
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(width, depth) }
        set { width = newValue.first; depth = newValue.second }
    }
    func path(in rect: CGRect) -> Path {
        let cx = center ?? rect.midX, edge = edgeOverride ?? (hanging ? CGFloat(-8) : depth)
        var p = Path()
        func tab(_ p: inout Path) {
            let sign: CGFloat = hanging ? 1 : -1
            let half = width / 2, shoulder = min(14, depth * 0.85), slant = min(depth * 0.32, half * 0.3)
            let corner = min(hanging ? radius : 9, min(depth * 0.45, half * 0.4))
            let ax = cx-half, tx = ax+slant, ty = edge+sign*depth
            let f = min(0.45, shoulder / max(depth, 0.1)), px = ax+slant*f, py = edge+sign*depth*f
            let qx = tx-slant*corner/max(depth,0.1), qy = ty-sign*corner
            p.addLine(to: .init(x: ax-shoulder,y: edge))
            p.addQuadCurve(to: .init(x:px,y:py), control:.init(x:ax,y:edge))
            p.addLine(to:.init(x:qx,y:qy))
            p.addQuadCurve(to:.init(x:tx+corner,y:ty),control:.init(x:tx,y:ty))
            p.addLine(to:.init(x:2*cx-tx-corner,y:ty))
            p.addQuadCurve(to:.init(x:2*cx-qx,y:qy),control:.init(x:2*cx-tx,y:ty))
            p.addLine(to:.init(x:2*cx-px,y:py))
            p.addQuadCurve(to:.init(x:2*cx-ax+shoulder,y:edge),control:.init(x:2*cx-ax,y:edge))
        }
        if hanging {
            p.move(to:.init(x:-4,y:edge));tab(&p);p.addLine(to:.init(x:rect.maxX+4,y:edge));p.addLine(to:.init(x:rect.maxX+4,y:0));p.addLine(to:.init(x:-4,y:0));p.closeSubpath()
        } else {
            let r = radius, w = rect.width-0.75, b = rect.height-0.75
            p.move(to:.init(x:0.75,y:b-r));p.addLine(to:.init(x:0.75,y:edge+r))
            p.addQuadCurve(to:.init(x:r,y:edge),control:.init(x:0.75,y:edge));tab(&p)
            p.addLine(to:.init(x:w-r,y:edge));p.addQuadCurve(to:.init(x:w,y:edge+r),control:.init(x:w,y:edge))
            p.addLine(to:.init(x:w,y:b-r));p.addQuadCurve(to:.init(x:w-r,y:b),control:.init(x:w,y:b))
            p.addLine(to:.init(x:r,y:b));p.addQuadCurve(to:.init(x:0.75,y:b-r),control:.init(x:0.75,y:b));p.closeSubpath()
        }
        return p
    }
}

/// Exact normal-mode solution of the source's 36 coupled surface springs.
/// This keeps its 900 neighbour stiffness, 26 restoring stiffness and 3.2 damping,
/// without integrating or publishing SwiftUI state on every display frame.
enum RpgInventorySurface {
    private static let count = 36
    private static let basis: [[Double]] = (0..<count).map { mode in
        (0..<count).map { column in cos(Double(mode) * .pi * (Double(column)+0.5) / Double(count)) }
    }
    private static let frequencies: [Double] = (0..<count).map { mode in
        sqrt(26 + 3600 * pow(sin(Double(mode) * .pi / Double(count*2)),2) - 1.6*1.6)
    }
    private static let coefficients: [String:[Double]] = Dictionary(uniqueKeysWithValues:RpgInventoryPotion.all.map { potion in
        let phase=Double(potion.attack)*0.17
        let velocity=(0..<count).map { i in
            let u=Double(i)/Double(count-1)
            return 46 * (sin(u * .pi*2+phase)*0.7+sin(u * .pi*3-phase)*0.3)
        }
        let coefficients=(0..<count).map { mode in
            zip(velocity,basis[mode]).reduce(0) { $0+$1.0*$1.1 } * (mode == 0 ? 1 : 2) / Double(count)
        }
        return (potion.id,coefficients)
    })
    private static let zero = [Float](repeating:0,count:count)
    static func heights(potion:String,force:Double,age:Double,calm:Bool) -> [Float] {
        guard !calm, age>=0, age<8, let velocity=coefficients[potion] else { return zero }
        let decay=force*exp(-1.6*age)
        let amplitudes=(0..<count).map { velocity[$0] / frequencies[$0] * decay * sin(frequencies[$0]*age) }
        return (0..<count).map { column in
            Float(max(-60,min(60,(0..<count).reduce(0) { $0+amplitudes[$1]*basis[$1][column] })))
        }
    }
}
