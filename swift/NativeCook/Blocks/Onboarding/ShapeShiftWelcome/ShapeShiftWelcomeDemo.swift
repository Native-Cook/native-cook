import SwiftUI

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
struct ShapeShiftWelcomeDemo: View {
    var body: some View {
        ShapeShiftWelcome(autoPlay: true)
    }
}

#Preview {
    ShapeShiftWelcomeDemo()
}
