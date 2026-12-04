import PhotoViewerKit
import SwiftUI
import UIKit

struct ViewerDemo: View {
    @State private var showingCover = false
    @State private var selection = 0
    @State private var favorites: Set<URL> = []

    private var items: [PhotoViewerItem] {
        [
            PhotoViewerItem(url: photoURL("forest"), title: "Forest", subtitle: "Landscapes", caption: "Forest overlooking the water",
                            accessibilityLabel: "Evergreen forest overlooking a blue lake"),
            PhotoViewerItem(url: photoURL("mountains"), title: "Mountains", subtitle: "Landscapes", caption: "Snow across the valley",
                            accessibilityLabel: "Snow-covered mountains and a forested valley"),
            PhotoViewerItem(url: photoURL("coast"), title: "Café", subtitle: "Everyday moments", caption: "A quiet coffee break",
                            accessibilityLabel: "Coffee cups on a wooden café table")
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Gallery") {
                    Button("Photos-style controls") {
                        presentPhotosStyle(showsCount: false)
                    }
                    Button("Photos controls with count") {
                        presentPhotosStyle(showsCount: true)
                    }
                    Button("Minimal controls") {
                        present(PhotoViewerController(items: items, controls: .minimal))
                    }
                    Button("System header") {
                        present(PhotoViewerController(items: items, headerStyle: .system, sharesImage: true, layout: .navigationBar))
                    }
                    Button("SwiftUI full-screen cover") {
                        selection = 0
                        showingCover = true
                    }
                }
                Section("Layouts and typography") {
                    Button("Share at top right") {
                        present(PhotoViewerController(items: items, sharesImage: true, layout: .navigationBar))
                    }
                    Button("Custom header fonts") {
                        present(PhotoViewerController(items: items, sharesImage: true, layout: .navigationBar,
                            headerAppearance: .init(titleFont: .systemFont(ofSize: 22, weight: .bold),
                                                    subtitleFont: .systemFont(ofSize: 11),
                                                    subtitleColor: .systemYellow)))
                    }
                    Button("Custom title view and bar order") {
                        present(PhotoViewerController(items: items, sharesImage: true, moreMenu: demoMenu,
                            layoutProvider: { context in
                                let label = UILabel()
                                label.text = context.item?.title?.uppercased()
                                label.font = .preferredFont(forTextStyle: .caption1)
                                label.textColor = .systemMint
                                label.sizeToFit()
                                let actions = demoToolbar(item: context.item ?? items[0], image: context.image)
                                return .init(leadingNavigationItems: [.close], trailingNavigationItems: [.share],
                                    toolbarItems: actions.centerItems.map { .custom($0) } + [.flexibleSpace, .more],
                                    titleView: label)
                            }))
                    }
                    Button("Custom overlay controls") {
                        present(PhotoViewerController(items: items, sharesImage: true,
                            layoutProvider: { context in
                                .init(overlayController: DemoOverlayController(context: context),
                                      showsHeader: false)
                            }))
                    }
                }
                Section("Loading") {
                    Button("Slow image — close while loading") {
                        present(PhotoViewerController(
                            images: [URL(string: "https://example.com/slow-image")!],
                            imageLoader: { _ in
                                try await Task.sleep(for: .seconds(20))
                                return try sampleImage()
                            }
                        ))
                    }
                    Button("Failed image — retry to load") {
                        var attempts = 0
                        present(PhotoViewerController(
                            images: [URL(string: "https://example.com/retry-image")!],
                            imageLoader: { _ in
                                attempts += 1
                                if attempts == 1 { throw URLError(.timedOut) }
                                return try sampleImage()
                            }
                        ))
                    }
                    Button("Permanent failure") {
                        present(PhotoViewerController(
                            images: [URL(string: "https://example.com/missing-image")!],
                            imageLoader: { _ in throw URLError(.fileDoesNotExist) }
                        ))
                    }
                    Button("Data URL") {
                        if let data = try? Data(contentsOf: photoURL("forest")),
                           let url = URL(string: "data:image/jpeg;base64," + data.base64EncodedString()) {
                            present(PhotoViewerController(images: [url], title: "Data URL", sharesImage: true, layout: .navigationBar))
                        }
                    }
                    Button("Empty gallery") {
                        present(PhotoViewerController(images: []))
                    }
                }
                Section("Custom integration") {
                    Button("Custom image loader") {
                        present(PhotoViewerController(
                            items: [PhotoViewerItem(url: URL(string: "https://example.com/custom-image")!,
                                                    title: "Custom loader", caption: "Supplied by the app")],
                            imageLoader: { _ in try sampleImage() }, sharesImage: true, layout: .navigationBar
                        ))
                    }
                    Button("Share original file and caption") {
                        present(PhotoViewerController(
                            items: items,
                            shareItems: { item in [item.url, item.caption ?? ""] }, layout: .navigationBar
                        ))
                    }
                }
            }
            .navigationTitle("PhotoViewerKit")
            .fullScreenCover(isPresented: $showingCover) {
                PhotoViewer(items: items, selection: $selection, onDismiss: {
                    showingCover = false
                }, sharesImage: true, layout: .navigationBar)
            }
            .transaction { $0.disablesAnimations = true }
        }
    }

    private func presentPhotosStyle(showsCount: Bool) {
        var controls = PhotoViewerControls.photos()
        controls.showsPositionLabel = showsCount
        present(PhotoViewerController(
            items: items, controls: controls, sharesImage: true,
            moreMenu: demoMenu,
            layoutProvider: { context in
                let actions = demoToolbar(item: context.item ?? items[0], image: context.image)
                return .init(leadingNavigationItems: [.close], trailingNavigationItems: [.more],
                    toolbarItems: [.share, .flexibleSpace] + actions.centerItems.map { .custom($0) }
                        + [.flexibleSpace] + actions.trailingItems.map { .custom($0) })
            }
        ))
    }

    private func demoMenu(item: PhotoViewerItem, image: UIImage?) -> UIMenu {
        let copy = UIAction(title: "Copy", image: UIImage(systemName: "document.on.document"),
                            attributes: image == nil ? .disabled : []) { _ in
            UIPasteboard.general.image = image
        }
        let duplicate = UIAction(title: "Duplicate", image: UIImage(systemName: "plus.square.on.square")) { _ in
            showDemoAction("Duplicate")
        }
        let hide = UIAction(title: "Hide", image: UIImage(systemName: "eye.slash")) { _ in showDemoAction("Hide") }
        let quickActions = UIMenu(options: .displayInline, children: [copy, duplicate, hide])
        quickActions.preferredElementSize = .medium
        return UIMenu(children: [
            quickActions,
            UIAction(title: "Show in Library", image: UIImage(systemName: "photo.on.rectangle")) { _ in showDemoAction("Show in Library") },
            UIAction(title: "Make Album Cover", image: UIImage(systemName: "photo")) { _ in showDemoAction("Make Album Cover") },
            UIMenu(title: "Set Rating", image: UIImage(systemName: "star"), children: (1...5).map { rating in
                UIAction(title: String(repeating: "★", count: rating)) { _ in showDemoAction("Rating: \(rating)") }
            }),
            UIAction(title: "Start Slideshow", image: UIImage(systemName: "play.rectangle")) { _ in showDemoAction("Start Slideshow") },
            UIMenu(title: "Add To", image: UIImage(systemName: "photo.stack"), children: [
                UIAction(title: "Album") { _ in showDemoAction("Add to Album") }
            ]),
            UIMenu(title: "Adjust Info", image: UIImage(systemName: "info.circle"), children: [
                UIAction(title: "Caption") { _ in showDemoAction("Adjust Caption") },
                UIAction(title: "Date and Time") { _ in showDemoAction("Adjust Date and Time") }
            ])
        ])
    }

    private func demoToolbar(item: PhotoViewerItem, image: UIImage?) -> PhotoViewerToolbar {
        let heart = UIBarButtonItem(image: UIImage(systemName: favorites.contains(item.url) ? "heart.fill" : "heart"), style: .plain, target: nil, action: nil)
        heart.accessibilityTraits = favorites.contains(item.url) ? [.button, .selected] : .button
        heart.accessibilityLabel = favorites.contains(item.url) ? "Remove favorite" : "Favorite photo"
        heart.primaryAction = UIAction { [weak heart] _ in
            guard let heart else { return }
            let selected = favorites.contains(item.url)
            if selected { favorites.remove(item.url) } else { favorites.insert(item.url) }
            heart.image = UIImage(systemName: selected ? "heart" : "heart.fill")
            heart.accessibilityTraits = selected ? .button : [.button, .selected]
            heart.accessibilityLabel = selected ? "Favorite photo" : "Remove favorite"
        }
        let info = UIBarButtonItem(image: UIImage(systemName: "info.circle"), style: .plain, target: nil, action: nil)
        info.width = 38
        info.accessibilityLabel = "Photo information"
        info.primaryAction = UIAction { _ in showDemoAction("Photo Information", message: item.caption ?? item.title ?? "Photo") }
        let adjustments = UIBarButtonItem(image: UIImage(systemName: "slider.horizontal.3"), style: .plain, target: nil, action: nil)
        adjustments.accessibilityLabel = "Adjust photo"
        adjustments.primaryAction = UIAction { _ in showDemoAction("Adjust Photo") }
        let delete = UIBarButtonItem(image: UIImage(systemName: "trash"), style: .plain, target: nil, action: nil)
        delete.accessibilityLabel = "Delete photo"
        delete.primaryAction = UIAction { _ in showDemoAction("Delete Photo") }
        return PhotoViewerToolbar(centerItems: [heart, info, adjustments], trailingItems: [delete])
    }

    private func showDemoAction(_ title: String, message: String = "Example action supplied by the demo app.") {
        guard var presenter = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        while let presented = presenter.presentedViewController { presenter = presented }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Done", style: .default))
        presenter.present(alert, animated: true)
    }

    private func photoURL(_ name: String) -> URL {
        Bundle.main.url(forResource: name, withExtension: "jpg")!
    }

    private func sampleImage() throws -> UIImage {
        guard let image = UIImage(contentsOfFile: photoURL("forest").path) else {
            throw URLError(.cannotDecodeContentData)
        }
        return image
    }

    private func present(_ viewer: PhotoViewerController) {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        viewer.present(from: root)
    }
}


/// Pass empty overlay space through to the viewer's paging and zoom gestures.
private final class DemoOverlayCanvas: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

@MainActor
private final class DemoOverlayController: UIViewController {
    private let context: PhotoViewerContext

    init(context: PhotoViewerContext) {
        self.context = context
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        view = DemoOverlayCanvas()
        view.backgroundColor = .clear
        let close = UIButton(type: .system)
        close.setTitle("Close", for: .normal)
        close.addAction(UIAction { [context] _ in context.dismiss() }, for: .touchUpInside)
        let share = UIButton(type: .system)
        share.setTitle("Share photo", for: .normal)
        share.setImage(UIImage(systemName: "square.and.arrow.up"), for: .normal)
        share.isEnabled = context.canShare
        share.addAction(UIAction { [context] _ in context.share() }, for: .touchUpInside)
        for button in [close, share] {
            if #available(iOS 26.0, *) {
                var config = UIButton.Configuration.glass()
                config.title = button.title(for: .normal)
                config.image = button.image(for: .normal)
                config.imagePadding = 8
                config.contentInsets = .init(top: 12, leading: 20, bottom: 12, trailing: 20)
                button.configuration = config
            }
            button.tintColor = .white
            button.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(button)
        }
        NSLayoutConstraint.activate([
            close.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            close.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            share.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            share.topAnchor.constraint(equalTo: close.topAnchor),
            share.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            close.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
}
