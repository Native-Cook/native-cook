import SwiftUI
import UIKit
import CoreText

// Original data and 402 pt layout from NitroUI RPG Inventory (MIT, Trần Đình Huy).
struct RpgInventoryImpulse {
    let date:Date
    let force:Double
}
struct RpgInventoryPotion: Identifiable {
    let id, name, bottle, tint, base, effect, desc: String
    let qty, attack, defense, magic: Int
    var level: Double { 0.22 + 0.78 * Double(qty) / 6 }
    var shaderSeed: Float { Float(["round":30,"hex":30,"cone":15,"drop":79,"onion":33][bottle] ?? 0)/97 }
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
        return .custom(bold ? "TixoraSans700" : "TixoraSans450", fixedSize: size)
    }
    private static let descriptors: [String:CTFontDescriptor] = {
        var result: [String:CTFontDescriptor] = [:]
        for name in ["display-450","display-700","icons"] {
            if let url=Bundle.main.url(forResource:"RpgInventory-"+name,withExtension:"ttf"),
               let data=try? Data(contentsOf:url),
               let descriptor=CTFontManagerCreateFontDescriptorFromData(data as CFData) { result[name]=descriptor }
        }
        return result
    }()
    static func nativeFont(_ size:CGFloat,bold:Bool,icons:Bool) -> UIFont {
        if let descriptor=descriptors[icons ? "icons" : bold ? "display-700" : "display-450"] {
            return CTFontCreateWithFontDescriptor(descriptor,size,nil) as UIFont
        }
        return UIFont.systemFont(ofSize:size,weight:bold ? .bold : .regular)
    }
    static func asset(_ name: String) -> Image {
        if let image = UIImage(named: "RpgInventory-" + name) { return Image(uiImage: image) }
        return Image("RpgInventory-" + name)
    }
}

/// The reference's one-point UILabel measurements are retained, while SwiftUI
/// renders the glyphs so UIKit subviews cannot strand ScrollView hit-testing.
struct RpgInventoryLabel: View {
    let text:String
    var size:CGFloat=15
    var bold=false
    var color=RpgInventoryStyle.text
    var icons=false
    @Environment(\.lineLimit) private var lineLimit
    @Environment(\.multilineTextAlignment) private var alignment
    var body:some View {
        RpgInventoryTextMeasure(text:text,size:size,bold:bold,icons:icons,lines:lineLimit ?? 0,alignment:alignment) {
            Text(text).font(Font(RpgInventoryStyle.nativeFont(size,bold:bold,icons:icons) as CTFont))
                .foregroundStyle(color).fixedSize(horizontal:true,vertical:false)
        }.allowsHitTesting(false)
    }
}

private struct RpgInventoryTextMeasure: Layout {
    let text:String
    let size:CGFloat
    let bold:Bool
    let icons:Bool
    let lines:Int
    let alignment:TextAlignment
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) -> CGSize {
        let label=UILabel();label.font=RpgInventoryStyle.nativeFont(size,bold:bold,icons:icons)
        label.text=text;label.numberOfLines=lines;label.lineBreakMode = .byTruncatingTail
        let measured=label.sizeThatFits(CGSize(width:proposal.width ?? .greatestFiniteMagnitude,height:proposal.height ?? .greatestFiniteMagnitude))
        return CGSize(width:proposal.width.map { min($0,ceil(measured.width)) } ?? ceil(measured.width),height:proposal.height.map { min($0,ceil(measured.height)) } ?? ceil(measured.height))
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        guard let text=subviews.first else { return }
        let x:CGFloat=alignment == .center ? bounds.midX : alignment == .trailing ? bounds.maxX : bounds.minX
        let anchor:UnitPoint=alignment == .center ? .center : alignment == .trailing ? .trailing : .leading
        text.place(at:CGPoint(x:x,y:bounds.midY),anchor:anchor,proposal:ProposedViewSize(bounds.size))
    }
}

/// Nitro projects its diagonal gradients in normalized view coordinates. SwiftUI
/// projects in physical points, so the end point must account for the aspect ratio.
struct RpgInventoryGameFill: View {
    var ember = false
    var body: some View {
        GeometryReader { g in
            let w=max(g.size.width,1),h=max(g.size.height,1)
            let c:CGFloat=1.16/(0.16/(w*w)+1/(h*h))
            LinearGradient(colors:(ember ? ["FF8452","F04A30","C92B20"] : ["5CCBFF","2EA8FF","1A84E4"]).map(RpgInventoryStyle.color),
                           startPoint:UnitPoint(x:0.3,y:0),
                           endPoint:UnitPoint(x:0.3+c*0.4/(w*w),y:c/(h*h)))
        }.allowsHitTesting(false)
    }
}

/// The original quote is a centered, wrapping row of individual words with a 4 pt
/// column gap and no row gap. A single Text uses its font's space advance instead.
struct RpgInventoryQuote: View {
    let entered: Bool
    let calm: Bool
    private let quote = "“The magical seal hums beneath your hand. It could be broken — but at a cost.”"
    var body: some View {
        RpgInventoryWordFlow {
            ForEach(Array(quote.split(separator:" ").enumerated()),id:\.element) { index,word in
                RpgInventoryLabel(text:String(word),size:16,color:RpgInventoryStyle.color("E3EEF6"))
                    .fixedSize()
                    .modifier(RpgInventoryReveal(entered:entered,delay:0.36+Double(index)*0.028,y:8,scale:1,calm:calm))
            }
        }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(quote)
    }
}

struct RpgInventoryWordFlow: Layout {
    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(Int,CGSize)]] {
        var result: [[(Int,CGSize)]] = [], row: [(Int,CGSize)] = []
        var used: CGFloat = 0
        for (index,subview) in subviews.enumerated() {
            let size=subview.sizeThatFits(.unspecified)
            if !row.isEmpty && used+4+size.width>width {
                result.append(row);row=[];used=0
            }
            used += (row.isEmpty ? 0 : 4)+size.width
            row.append((index,size))
        }
        if !row.isEmpty { result.append(row) }
        return result
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width=proposal.width ?? .infinity
        let lines=rows(subviews,width:width)
        return CGSize(width:proposal.width ?? lines.map { $0.reduce(0) { $0+$1.1.width }+CGFloat(max(0,$0.count-1))*4 }.max() ?? 0,
                      height:lines.reduce(0) { $0+($1.map(\.1.height).max() ?? 0) })
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y=bounds.minY
        for row in rows(subviews,width:bounds.width) {
            let width=row.reduce(0) { $0+$1.1.width }+CGFloat(max(0,row.count-1))*4
            let height=row.map(\.1.height).max() ?? 0
            var x=bounds.midX-width/2
            for (index,size) in row {
                subviews[index].place(at:CGPoint(x:x,y:y),anchor:.topLeading,proposal:ProposedViewSize(size))
                x += size.width+4
            }
            y += height
        }
    }
}

/// The source Odometer gives digits fixed slots instead of using proportional text.
struct RpgInventoryOdometer: View {
    let value: String
    let size: CGFloat
    var color = RpgInventoryStyle.text
    private var line: CGFloat { (size*1.28).rounded() }
    private var digit: CGFloat { (size*0.62).rounded() }
    var body: some View {
        HStack(spacing:0) {
            ForEach(Array(value.enumerated()),id:\.offset) { _,character in
                if let n=character.wholeNumberValue {
                    VStack(spacing:0) {
                        ForEach(0..<10,id:\.self) { d in
                            RpgInventoryLabel(text:String(d),size:size,bold:true,color:color)
                                .frame(width:digit,height:line)
                                .opacity(d == n ? 1 : 0)
                        }
                    }.offset(y:-CGFloat(n)*line)
                        .frame(width:digit,height:line,alignment:.top)
                        .clipped()
                } else {
                    RpgInventoryLabel(text:String(character),size:size,bold:true,color:color)
                        .frame(height:line)
                }
            }
        }.frame(height:line)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(value)
    }
}

struct RpgInventoryBottle: View {
    let potion:RpgInventoryPotion
    var impulse:Date
    var force:Double
    var velocity:Double
    var live:Bool
    var glow:Double
    var aura:Double
    @Environment(\.accessibilityReduceMotion) private var calm
    @Environment(\.displayScale) private var displayScale
    @State private var engine:RpgInventoryLiquidEngine
    @State private var running=true
    init(potion:RpgInventoryPotion,impulse:Date = .distantPast,force:Double=2.6,velocity:Double=0,live:Bool=true,glow:Double=0.6,aura:Double=0,seed:UInt32?=nil) {
        self.potion=potion;self.impulse=impulse;self.force=force;self.velocity=velocity;self.live=live;self.glow=glow;self.aura=aura
        let configuredSeed=UserDefaults.standard.object(forKey:"rpgLiquidSeed") as? NSNumber
        _engine=State(initialValue:RpgInventoryLiquidEngine(seed:seed ?? configuredSeed?.uint32Value ?? UInt32.random(in:UInt32.min...UInt32.max),level:Float(potion.level),glow:Float(glow),aura:Float(aura)))
    }
    var body:some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm || !running)) { clock in
                let alive=advance(clock.date)
                let beads=engine.drawingBubbles(meta:potion.meta)
                let t=calm || !live ? 0 : engine.time
                let h=min(g.size.height,g.size.width*768/640)*0.9,w=h*640/768
                let agitation=min(1,abs(engine.tiltSpeed)*0.5+abs(engine.tilt)*1.5)
                ZStack {
                    Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryAura(.float2(g.size),.float(t),.color(RpgInventoryStyle.color(potion.tint)),.color(RpgInventoryStyle.color(potion.base)),.float4(potion.meta.x,potion.meta.y,potion.meta.z,potion.meta.w),.float(engine.aura),.float(engine.glow),.float(potion.shaderSeed)))
                    RpgInventoryStyle.asset(potion.bottle+"-mask.png").resizable()
                        .layerEffect(ShaderLibrary.rpgInventoryPotion(.float2(w,h),.float(t),.color(RpgInventoryStyle.color(potion.tint)),.color(RpgInventoryStyle.color(potion.base)),.float4(potion.meta.x,potion.meta.y,potion.meta.z,potion.meta.w),.float(engine.level),.float(engine.tilt),.float(agitation),.float(potion.shaderSeed),.float(potion.cavityTop*768),.floatArray(engine.heights),.floatArray(beads),.floatArray(engine.drawingPops),.float(engine.glow),.float(live && !calm ? 1 : 0),.float(640/(w*displayScale))),maxSampleOffset:CGSize(width:w,height:h))
                        .frame(width:w,height:h)
                    RpgInventoryStyle.asset(potion.bottle+"-glass.png").resizable().frame(width:w,height:h)
                    RpgInventoryBottleGlints(glints:engine.glints,meta:potion.meta).frame(width:w,height:h)
                }.frame(width:g.size.width,height:g.size.height)
                    .onChange(of:alive,initial:true) { _,value in running=value;if !value { engine.pause() } }
                    .onChange(of:impulse) { _,_ in running=true }
                    .onChange(of:velocity) { _,_ in running=true }
                    .onChange(of:live) { _,_ in running=true }
                    .onChange(of:potion.id) { _,_ in running=true }
                    .onChange(of:glow) { _,_ in running=true }
                    .onChange(of:aura) { _,_ in running=true }
            }
        }.accessibilityLabel(potion.name).allowsHitTesting(false)
    }
    private func advance(_ date:Date) -> Bool {
        if impulse>engine.lastImpulse {
            engine.lastImpulse=impulse
            if !calm { engine.slosh(Float(force)) }
        }
        engine.advance(date:date,velocity:Float(velocity),level:Float(potion.level),glow:Float(glow),aura:Float(aura),animating:live && !calm,calm:calm)
        return !calm && engine.alive(level:Float(potion.level),glow:Float(glow),aura:Float(aura),animating:live)
    }
}

struct RpgInventoryBottleGlints: View {
    let glints:[RpgInventoryLiquidGlint]
    let meta:SIMD4<Float>
    var body:some View {
        Canvas(opaque:false,colorMode:.nonLinear,rendersAsynchronously:false) { context,size in
            context.scaleBy(x:size.width/640,y:size.height/768)
            context.blendMode = .plusLighter
            for glint in glints {
                let life=glint.age/0.9,s=sin(life*Float(Double.pi)),length=28*s
                let x=(meta.x+glint.x*(meta.y-meta.x))*640,y=(meta.z+(meta.w-meta.z)*glint.y)*768
                var p=Path();p.move(to:CGPoint(x:0,y:CGFloat(-length)))
                p.addQuadCurve(to:CGPoint(x:CGFloat(length*0.3),y:0),control:.zero)
                p.addQuadCurve(to:CGPoint(x:0,y:CGFloat(length)),control:.zero)
                p.addQuadCurve(to:CGPoint(x:CGFloat(-length*0.3),y:0),control:.zero)
                p.addQuadCurve(to:CGPoint(x:0,y:CGFloat(-length)),control:.zero);p.closeSubpath()
                var c=context;c.translateBy(x:CGFloat(x),y:CGFloat(y));c.rotate(by:.degrees(Double(life*40)))
                c.fill(p,with:.color(.white.opacity(Double(0.9*s))))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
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
    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat,CGFloat>> {
        get { .init(width,.init(depth,center ?? -1)) }
        set { width=newValue.first;depth=newValue.second.first;center=newValue.second.second<0 ? nil : newValue.second.second }
    }
    func path(in rect: CGRect) -> Path {
        let cx = center ?? rect.midX, edge = edgeOverride ?? (hanging ? CGFloat(-8) : depth)
        var p = Path()
        func tab(_ p: inout Path) {
            let sign: CGFloat = hanging ? 1 : -1
            let half = width / 2, shoulder = min(14, depth * 0.85), slant = min(depth * 0.32, half * 0.3)
            guard half>=1,depth>=0.5 else { return }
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
            p.move(to:.init(x:-4,y:edge));tab(&p);p.addLine(to:.init(x:rect.maxX+4,y:edge));p.addLine(to:.init(x:rect.maxX+4,y:-4));p.addLine(to:.init(x:-4,y:-4));p.closeSubpath()
        } else {
            let l:CGFloat=0.75,w=rect.width-0.75,b=rect.height-0.75
            let r=min(radius,min((w-l)/2,(b-edge)/2))
            func corner(_ p:inout Path,_ start:CGPoint,_ control:CGPoint,_ end:CGPoint) {
                p.addCurve(to:end,
                           control1:CGPoint(x:start.x+(control.x-start.x)*0.55,y:start.y+(control.y-start.y)*0.55),
                           control2:CGPoint(x:end.x+(control.x-end.x)*0.55,y:end.y+(control.y-end.y)*0.55))
            }
            p.move(to:.init(x:0.75,y:b-r));p.addLine(to:.init(x:0.75,y:edge+r))
            corner(&p,CGPoint(x:l,y:edge+r),CGPoint(x:l,y:edge),CGPoint(x:l+r,y:edge));tab(&p)
            p.addLine(to:.init(x:w-r,y:edge));corner(&p,CGPoint(x:w-r,y:edge),CGPoint(x:w,y:edge),CGPoint(x:w,y:edge+r))
            p.addLine(to:.init(x:w,y:b-r));corner(&p,CGPoint(x:w,y:b-r),CGPoint(x:w,y:b),CGPoint(x:w-r,y:b))
            p.addLine(to:.init(x:l+r,y:b));corner(&p,CGPoint(x:l+r,y:b),CGPoint(x:l,y:b),CGPoint(x:l,y:b-r));p.closeSubpath()
        }
        return p
    }
}
