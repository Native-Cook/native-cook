import SwiftUI

/// The block fills the screen and draws its own island, so it is shown without a stage.
struct IslandRideTrackerDemo: View {
    var body: some View {
        IslandRideTracker(autoPlay: true)
    }
}

#Preview {
    IslandRideTrackerDemo()
}
