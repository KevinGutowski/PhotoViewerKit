# PhotoViewerKit

A SwiftUI image viewer for iOS with swipe paging, pinch and double-tap zoom,
interactive dismissal, and a synchronized thumbnail filmstrip.

- Swipe between photos or select a thumbnail in the filmstrip.
- Pull down or pinch inward to dismiss.
- Animate from a source image into the viewer and back.
- Customize the header, controls, and SF Symbols.
- Share a URL or open the original image.
- Supports VoiceOver, Dynamic Type, and Reduce Motion.

## Requirements

- iOS 17 or later
- Swift 6
- Xcode 26 or later

## Installation

In Xcode, choose **File → Add Package Dependencies…** and enter:

```text
https://github.com/KevinGutowski/PhotoViewerKit
```

Add the **PhotoViewerKit** library to your app target.

For a Swift package dependency:

```swift
.package(
    url: "https://github.com/KevinGutowski/PhotoViewerKit",
    from: "0.1.0"
)
```

Add the product to the target that uses the viewer:

```swift
.product(name: "PhotoViewerKit", package: "PhotoViewerKit")
```

## Basic use

```swift
import PhotoViewerKit
import SwiftUI

struct GalleryButton: View {
    let photos: [URL]
    @State private var selection = 0
    @State private var showingViewer = false

    var body: some View {
        Button("Open photos") {
            showingViewer = true
        }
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
```

`shareURL` and `externalURL` are optional. When omitted, the corresponding
system toolbar items are omitted too.

## Controls and icons

Use the minimal preset for an `X`, no header or menu, and only the centered
position label beneath the filmstrip:

```swift
PhotoViewer(
    images: photos,
    selection: $selection,
    controls: .minimal
)
```

Every control can be hidden or assigned a different SF Symbol. Set an icon to
`nil` to hide that control. The position label is static text, not a button:

```swift
PhotoViewer(
    images: photos,
    selection: $selection,
    controls: PhotoViewerControls(
        closeSystemImage: "multiply",
        showsHeader: false,
        moreSystemImage: nil,
        shareSystemImage: "paperplane",
        externalSystemImage: nil,
        showsPositionLabel: true
    ),
    shareURL: photos[selection]
)
```

## Header styles

The default `.photos` style displays the title in a compact glass container:

```swift
PhotoViewer(
    images: photos,
    selection: $selection,
    title: "Weekend",
    headerStyle: .photos
)
```

Use `.system` to let `UINavigationBar` present the title and subtitle using its
standard layout instead:

```swift
PhotoViewer(
    images: photos,
    selection: $selection,
    title: "Weekend",
    headerStyle: .system
)
```

Both styles support the close button and menu. On systems before iOS
26, where navigation-item subtitles are unavailable, both use the package's
compatible two-line title view.

## Matched source transition

For a source-image handoff, keep the source view mounted beneath the viewer and
pass its frame in global coordinates:

```swift
struct SourceFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

struct MatchedGallery: View {
    let photos: [URL]
    @State private var sourceFrame: CGRect?
    @State private var selection = 0
    @State private var showingViewer = false

    var body: some View {
        ZStack {
            AsyncImage(url: photos[selection]) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                ProgressView()
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: SourceFrameKey.self,
                        value: proxy.frame(in: .global)
                    )
                }
            }
            .onTapGesture { showingViewer = true }

            if showingViewer {
                PhotoViewer(
                    images: photos,
                    selection: $selection,
                    title: "Weekend",
                    sourceFrame: sourceFrame,
                    onDismiss: { showingViewer = false }
                )
                .zIndex(1)
            }
        }
        .onPreferenceChange(SourceFrameKey.self) { sourceFrame = $0 }
    }
}
```

If the source image is already decoded, prime the transition cache before
presenting for the opening transition:

```swift
PhotoViewer.prime(sourceUIImage, for: photos[selection])
```

## Loading and accessibility

The viewer loads the selected image and its immediate neighbors. Image downloads
are shared between concurrent requests, and decoded images and thumbnails use
bounded memory caches.

VoiceOver exposes the active image, zoom actions, thumbnail selection, and photo
position. The accessibility escape gesture dismisses the viewer. Reduce Motion
disables the opening transition, paging parallax, and settling animations.

## License

[MIT](LICENSE).
