# PhotoViewerKit

A reusable SwiftUI image viewer with the interaction model people expect from
Apple Photos: matched opening and closing transitions, native paging and zoom,
an interactive pull-to-dismiss gesture, and a synchronized filmstrip with
selection haptics.

The package uses only public SwiftUI and UIKit APIs. It does not link or call
Photos private frameworks. Apple and Photos are trademarks of Apple Inc.; this
project is independent and is not affiliated with or endorsed by Apple.

## Requirements

- iOS 17 or later
- Xcode 26 or later
- Swift 6

## Installation

In Xcode, choose **File → Add Package Dependencies…** and enter:

```text
https://github.com/KevinGutowski/PhotoViewerKit
```

Or add it to `Package.swift`:

```swift
.package(
    url: "https://github.com/KevinGutowski/PhotoViewerKit",
    from: "0.1.0"
)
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

The Photos-inspired contained header is the default:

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

Both styles retain the native back and menu bar items. On systems before iOS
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
presenting for a zero-wait first frame:

```swift
PhotoViewer.prime(sourceUIImage, for: photos[selection])
```

## Behavior

- A source snapshot moves into the full-size aspect-fit destination and returns
  to the currently selected source frame on dismissal.
- A native `UIScrollView` owns one-page horizontal paging. Page release uses
  both target offset and velocity and cannot stop between photos.
- Each photo owns a nested zoom scroll view with pinch, double-tap, bounce, and
  additional zoomed pan padding so corners can move toward screen center.
- Pull dismissal tracks only the active image. Navigation chrome remains
  stationary and fades independently.
- The filmstrip receives the pager's fractional position continuously. The
  outgoing and incoming expanded cells, their adjacent gaps, and strip offset
  interpolate from that same value.
- Dragging the filmstrip produces selection haptics at photo boundaries. The
  selected thumbnail widens after the strip settles.
- Only the selected full-size image and its immediate neighbors are loaded.
  Duplicate requests share an in-flight task; decoded images and thumbnails
  use bounded memory caches.
- VoiceOver exposes the active photo, zoom actions, escape dismissal, every
  filmstrip item, and the current photo count.
- Reduce Motion removes the opening transition and settling animations.
- Navigation and toolbar controls use real UIKit containers and bar items, so
  their appearance follows the installed iOS release.

## Architecture

The implementation intentionally avoids one giant SwiftUI gesture layer:

```text
SwiftUI presentation and selection binding
└── UINavigationController (stationary system chrome)
    └── Gallery surface
        ├── Horizontal pager
        │   └── Per-page zoom scroll view
        ├── Interactive image-only dismissal tracker
        └── Synchronized filmstrip scroll view
```

This separation is what keeps horizontal paging, zooming, vertical dismissal,
and chrome visibility from fighting over the same gesture state.

## Scope

The first release is deliberately URL-backed and iOS-only. It does not include
a photo grid, Photos-library authorization, editing, video playback, Live
Photos, persistence, analytics, or a general image-downloading framework.

## License

MIT. See [LICENSE](LICENSE).
