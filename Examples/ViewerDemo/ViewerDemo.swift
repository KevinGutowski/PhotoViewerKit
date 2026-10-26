import PhotoViewerKit
import SwiftUI

struct ViewerDemo: View {
    private let photos = [
        URL(string: "https://picsum.photos/id/10/1800/1200")!,
        URL(string: "https://picsum.photos/id/29/1800/1200")!,
        URL(string: "https://picsum.photos/id/42/1800/1200")!
    ]

    @State private var selection = 0
    @State private var showingViewer = false

    var body: some View {
        Button("Open photos") { showingViewer = true }
            .fullScreenCover(isPresented: $showingViewer) {
                PhotoViewer(
                    images: photos,
                    selection: $selection,
                    title: "Weekend",
                    shareURL: photos[selection],
                    externalURL: photos[selection],
                    onDismiss: { showingViewer = false }
                )
            }
    }
}
