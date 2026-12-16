import SwiftUI

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
struct SearchPillExpandDemo: View {
    var body: some View {
        SearchPillExpand(autoPlay: true)
    }
}

#Preview {
    SearchPillExpandDemo()
}
