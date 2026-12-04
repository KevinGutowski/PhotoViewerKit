# PhotoViewerKit

A SwiftUI image viewer for iOS with swipe paging, pinch and double-tap zoom,
interactive dismissal, and a synchronized thumbnail filmstrip.

- Swipe between photos or select a thumbnail in the filmstrip.
- Pull down or pinch inward to dismiss.
- Animate from a source image into the viewer and back.
- Customize the header, controls, and SF Symbols.
- Share a URL or open the original image.
- Supports VoiceOver, Dynamic Type, and Reduce Motion.

## Screenshots

Real captures from the [demo app](#demo-app). Select any image to open the full screenshot.

<table>
  <tr>
    <td align="center"><a href="Docs/Screenshots/photos-controls.png"><img src="Docs/Screenshots/photos-controls.png" width="220" alt="Gallery with native grouped actions, captions, and a filmstrip"></a><br><strong>Photos-style controls</strong></td>
    <td align="center"><a href="Docs/Screenshots/photos-count.png"><img src="Docs/Screenshots/photos-count.png" width="220" alt="Gallery with a separate photo count above the toolbar"></a><br><strong>Optional photo count</strong></td>
    <td align="center"><a href="Docs/Screenshots/minimal-controls.png"><img src="Docs/Screenshots/minimal-controls.png" width="220" alt="Minimal viewer with Close and a photo count"></a><br><strong>Minimal controls</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="Docs/Screenshots/system-header.png"><img src="Docs/Screenshots/system-header.png" width="220" alt="Gallery using the native navigation title and subtitle"></a><br><strong>System header</strong></td>
    <td align="center"><a href="Docs/Screenshots/swiftui-cover.png"><img src="Docs/Screenshots/swiftui-cover.png" width="220" alt="PhotoViewer presented in a transparent SwiftUI full-screen cover"></a><br><strong>SwiftUI cover</strong></td>
    <td align="center"><a href="Docs/Screenshots/overflow-menu.png"><img src="Docs/Screenshots/overflow-menu.png" width="220" alt="App-provided native menu with Copy, Duplicate, Hide, and additional actions"></a><br><strong>Native overflow menu</strong></td>
  </tr>
</table>

<details>
<summary>Loading, recovery, and integration examples</summary>

### Loading and recovery

<table>
  <tr>
    <td align="center"><a href="Docs/Screenshots/slow-loading.png"><img src="Docs/Screenshots/slow-loading.png" width="220" alt="Pending image request with a spinner and an available Close button"></a><br><strong>Slow loading</strong></td>
    <td align="center"><a href="Docs/Screenshots/retry-failure.png"><img src="Docs/Screenshots/retry-failure.png" width="220" alt="Failed image with an error message and Retry button"></a><br><strong>Load failure with Retry</strong></td>
    <td align="center"><a href="Docs/Screenshots/retry-recovered.png"><img src="Docs/Screenshots/retry-recovered.png" width="220" alt="Image successfully loaded after tapping Retry"></a><br><strong>After Retry</strong></td>
  </tr>
  <tr>
    <td align="center"><a href="Docs/Screenshots/permanent-failure.png"><img src="Docs/Screenshots/permanent-failure.png" width="220" alt="Persistent image failure that remains dismissible"></a><br><strong>Permanent failure</strong></td>
    <td align="center"><a href="Docs/Screenshots/empty-gallery.png"><img src="Docs/Screenshots/empty-gallery.png" width="220" alt="Empty viewer with an available Close button"></a><br><strong>Empty gallery</strong></td>
    <td align="center"><a href="Docs/Screenshots/data-url.png"><img src="Docs/Screenshots/data-url.png" width="220" alt="Image decoded directly from a data URL"></a><br><strong>Data URL</strong></td>
  </tr>
</table>

### App integration

<table>
  <tr>
    <td align="center"><a href="Docs/Screenshots/custom-loader.png"><img src="Docs/Screenshots/custom-loader.png" width="220" alt="Image and caption supplied by the host app"></a><br><strong>Custom image loader</strong></td>
    <td align="center"><a href="Docs/Screenshots/custom-sharing.png"><img src="Docs/Screenshots/custom-sharing.png" width="220" alt="Viewer configured with custom sharing items"></a><br><strong>Original file and caption</strong></td>
    <td align="center"><a href="Docs/Screenshots/share-sheet.png"><img src="Docs/Screenshots/share-sheet.png" width="220" alt="Native sharing sheet with the original image file supplied by the app"></a><br><strong>System share sheet</strong></td>
  </tr>
</table>

</details>

## Requirements

- iOS 17 or later
- Swift 6
- Xcode 26 or later

## Installation

The APIs and demo shown here are available on `main`. The latest tagged release is [0.1.0](https://github.com/KevinGutowski/PhotoViewerKit/tree/v0.1.0).

In Xcode, choose **File → Add Package Dependencies…**, select the **Branch** rule with `main`, and enter:

```text
https://github.com/KevinGutowski/PhotoViewerKit
```

Add the **PhotoViewerKit** library to your app target.

For a Swift package dependency:

```swift
.package(
    url: "https://github.com/KevinGutowski/PhotoViewerKit",
    branch: "main"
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

## Image loading

The default loader supports HTTP(S), local `file://` URLs, and `data:` URLs.
HTTP requests use `URLSession.shared`, including its shared cookies, with a
30-second request timeout. Non-success HTTP responses fail the load.

Images are decoded with ImageIO, including orientation handling, at a maximum
of 4096 pixels on the longest side. Filmstrip thumbnails use a 240-pixel limit.
SVG requires a custom loader that renders it to a `UIImage`.

The default cache holds up to 12 decoded images and 48 thumbnails. Concurrent
downloads for the same URL are shared. The selected full-size image and its
neighbors are loaded as you navigate; the filmstrip requests thumbnails.

### Custom loader

Supply an async loader to use your own session, headers, authentication, cache,
or image renderer:

```swift
PhotoViewer(
    images: photos,
    selection: $selection,
    imageLoader: { url in
        var request = URLRequest(url: url)
        request.setValue("Bearer " + accessToken, forHTTPHeaderField: "Authorization")
        let (data, response) = try await authenticatedSession.data(for: request)
        if let http = response as? HTTPURLResponse,
           !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        guard let image = UIImage(data: data) else {
            throw URLError(.cannotDecodeContentData)
        }
        return image
    },
    onLoadFailure: { url, error in
        handleImageFailure(url, error)
    }
)
```

The loader runs on the main actor and can suspend for asynchronous work. Move
expensive decoding or rendering off the main actor. It supplies full-size images
and filmstrip thumbnails, with requests shared for the same URL. Custom image
sizes are controlled by your loader.

Each custom-loader presentation has its own caches, so authenticated images
cannot be reused by another viewer’s loader. Keep the loader stable for the
duration of a presentation.

### Loading failures

The viewer shows a backdrop and loading indicator while the opening image loads.
Controls appear within 250 milliseconds, and Close and the accessibility escape
gesture work throughout loading. A failed image replaces its spinner with
**Couldn’t Load Photo** and **Retry**. You can also move to another photo or close
the viewer.

`onLoadFailure` receives the URL and error for failed full-size page requests,
including neighboring pages loaded in advance. Thumbnail-only failures show a
warning symbol in the filmstrip. Cancelled presentations do not report failures.

### Priming

`PhotoViewer.prime(image, for: url)` immediately seeds the default image cache.
The most recently primed image for a URL replaces the old one and supplies its
filmstrip thumbnail too. Custom loaders use their own caches.

To preload with the default loader and receive success or failure, use:

```swift
do {
    let image = try await PhotoViewer.prime(photoURL)
    // The image is cached for presentation.
} catch {
    handleImageFailure(photoURL, error)
}
```

## Per-photo metadata

Use `items:` to provide a title, caption, and VoiceOver description for each photo:

```swift
PhotoViewer(
    items: [
        PhotoViewerItem(
            url: mountainURL,
            title: "Mountain",
            caption: "Sunset over the ridge",
            accessibilityLabel: "Snow-covered mountain at sunset"
        ),
        PhotoViewerItem(url: lakeURL, title: "Lake")
    ],
    selection: $selection,
    title: "Weekend"
)
```

The selected item’s title overrides the gallery title. Captions appear above the
filmstrip with up to three lines and fade with the controls. VoiceOver uses the
item’s accessibility label, then its caption, then its photo position.

## Sharing

Use `sharesImage: true` to share the loaded `UIImage` without requiring a public
URL. The share control stays disabled until that image is ready.

For custom activity items, supply a closure evaluated when Share is tapped:

```swift
PhotoViewer(
    items: items,
    selection: $selection,
    shareItems: { item in
        [item.caption ?? "", item.url]
    }
)
```

Custom `shareItems` take precedence over `sharesImage`, followed by the existing
`shareURL`. Returning an empty array skips presentation of the share sheet.

## UIKit

`PhotoViewerController` manages the native viewer, transparent overlay, and
dismissal. Use `present(from:)` to avoid an additional system modal animation:

```swift
let viewer = PhotoViewerController(
    items: items,
    selection: 0,
    sharesImage: true,
    onDismiss: { }
)
viewer.onSelectionChanged = { index in
    // Update the source gallery.
}
viewer.present(from: self)
```

The controller also accepts `images:`, custom loading, failure callbacks, source
frames, controls, and sharing options. `selectedIndex` reports its current photo.
UIKit callers can dismiss it directly with `dismiss(animated: false)`.

## Accessibility

VoiceOver exposes the active image, zoom actions, thumbnail selection, and photo
position. The accessibility escape gesture dismisses the viewer. Reduce Motion
disables the opening transition, paging parallax, and settling animations.

## Versioning

Tagged patches within a 0.x minor line preserve source compatibility. A new minor version, such as 0.2.0, may change APIs. To use tagged releases and pin the minor line:

```swift
.package(
    url: "https://github.com/KevinGutowski/PhotoViewerKit",
    .upToNextMinor(from: "0.1.0")
)
```

See [CHANGELOG.md](CHANGELOG.md) for release changes.

## License

[MIT](LICENSE).

## Demo app

Open [ViewerDemo.xcodeproj](Examples/ViewerDemo/ViewerDemo.xcodeproj), choose the **ViewerDemo** scheme, and run on an iPhone or Simulator. Select your development team to run on a physical device. [View the example menu](Docs/Screenshots/demo-index.png).

The demo includes paging, zoom, dismissal, captions, sharing, SwiftUI presentation, custom loading, local files, data URLs, and simulated slow or failed requests with retry. Its sample photos are bundled, so the gallery works offline.

Sample photographs are from [Lorem Picsum](https://picsum.photos/), photo IDs 10, 29, and 42.

The header shows an item’s optional `title` and `subtitle`. The photo count appears only beneath the filmstrip. Swipe inward from the leading screen edge to close, including while an image is loading or has failed.

## Custom controls

The overflow button is hidden unless you provide a nonempty `moreMenu`. Sharing is not duplicated there. Both SwiftUI and UIKit entry points accept `moreMenu` and `toolbar` providers, which receive the selected item and its currently loaded image.

```swift
PhotoViewerController(
    items: photos,
    sharesImage: true,
    moreMenu: { item, image in
        UIMenu(children: [
            UIAction(title: "Copy Caption", image: UIImage(systemName: "text.bubble")) { _ in
                UIPasteboard.general.string = item.caption
            }
        ])
    },
    toolbar: { item, image in
        PhotoViewerToolbar(centerItems: [favoriteButton, infoButton, editButton],
                           trailingItems: [deleteButton])
    }
)
```

Sharing occupies the leading position when custom toolbar actions are supplied. Center actions share a native toolbar background; trailing actions sit separately. The app owns their behavior and state. The bundled demo includes Photos-style menu and toolbar examples; its editing and library actions demonstrate callbacks only.

`controls.showsPositionLabel = false` uses the filmstrip layout without a count. Enabling it reserves a separate, Dynamic Type-sized line above the toolbar and moves the filmstrip upward by that line’s height and spacing.
