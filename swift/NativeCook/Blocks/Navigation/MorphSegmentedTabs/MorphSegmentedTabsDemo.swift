import SwiftUI

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
struct MorphSegmentedTabsDemo: View {
    var body: some View {
        MorphSegmentedTabs(autoPlay: true)
    }
}

#Preview {
    MorphSegmentedTabsDemo()
}
