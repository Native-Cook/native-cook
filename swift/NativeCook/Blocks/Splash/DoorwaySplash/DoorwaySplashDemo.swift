import SwiftUI

struct DoorwaySplashDemo: View {
    var body: some View {
        DoorwaySplash(autoPlay: true).ignoresSafeArea().statusBarHidden()
    }
}

#Preview {
    DoorwaySplashDemo()
}
