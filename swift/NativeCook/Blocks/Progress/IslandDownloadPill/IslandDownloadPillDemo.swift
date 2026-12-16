import SwiftUI

/// The block fills the screen and draws its own island, so it is shown without a stage.
struct IslandDownloadPillDemo: View {
    var body: some View {
        IslandDownloadPill(autoPlay: true)
    }
}

#Preview {
    IslandDownloadPillDemo()
}
