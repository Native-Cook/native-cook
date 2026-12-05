import SwiftUI

struct RpgInventoryMeter: View, Animatable {
    var value: Double
    var calm: Bool
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryMeter(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16)),.float(value)))
            }
        }.shadow(color:RpgInventoryStyle.azure.opacity(0.2),radius:6)
        .accessibilityLabel("Experience \(Int(value*100)) percent")
    }
}
struct RpgInventorySeal: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventorySeal(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}
struct RpgInventorySheen: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventorySheen(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}
struct RpgInventoryHaze: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/30,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryHaze(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}

struct RpgInventoryReveal: ViewModifier {
    var entered: Bool
    var delay: Double
    var y: CGFloat
    var scale: CGFloat
    var calm: Bool
    func body(content: Content) -> some View {
        content.opacity(entered || calm ? 1 : 0.25)
            .scaleEffect(entered || calm ? 1 : scale)
            .offset(y:entered || calm ? 0 : y)
            .animation(calm ? nil : .spring(response:0.34,dampingFraction:0.88).delay(entered ? delay : 0),value:entered)
    }
}
