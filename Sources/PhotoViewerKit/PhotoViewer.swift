import Foundation
import ImageIO
import SwiftUI
import UIKit

/// Selects how the viewer presents its navigation title and photo position.
public enum PhotoViewerHeaderStyle: Equatable, Sendable {
    /// A compact, 44-point Liquid Glass title container.
    case photos

    /// The navigation bar's standard title and subtitle presentation.
    case system
}

/// Chooses which viewer controls are visible and which SF Symbols they use.
/// Set an icon to `nil` to hide that control.
public struct PhotoViewerControls: Equatable, Sendable {
    public var closeSystemImage: String?
    public var showsHeader: Bool
    public var moreSystemImage: String?
    public var shareSystemImage: String?
    public var externalSystemImage: String?
    public var showsPositionLabel: Bool

    public init(
        closeSystemImage: String? = "chevron.backward",
        showsHeader: Bool = true,
        moreSystemImage: String? = "ellipsis",
        shareSystemImage: String? = "square.and.arrow.up",
        externalSystemImage: String? = "safari",
        showsPositionLabel: Bool = true
    ) {
        self.closeSystemImage = closeSystemImage
        self.showsHeader = showsHeader
        self.moreSystemImage = moreSystemImage
        self.shareSystemImage = shareSystemImage
        self.externalSystemImage = externalSystemImage
        self.showsPositionLabel = showsPositionLabel
    }

    public static func photos(externalSystemImage: String = "safari") -> Self {
        Self(externalSystemImage: externalSystemImage)
    }

    public static let minimal = Self(
        closeSystemImage: "xmark",
        showsHeader: false,
        moreSystemImage: nil,
        shareSystemImage: nil,
        externalSystemImage: nil,
        showsPositionLabel: true
    )
}

/// A URL-backed image viewer with paging, zoom, dismissal gestures, and a filmstrip.
///
/// Present the viewer in an overlay or full-screen cover. Pass the source
/// image's global frame to animate between the source and the viewer.
@MainActor
public struct PhotoViewer: View {
    public var images: [URL] { items.map(\.url) }
    public let items: [PhotoViewerItem]
    @Binding public var selection: Int
    public let title: String
    public let headerStyle: PhotoViewerHeaderStyle
    public let controls: PhotoViewerControls
    public let sourceFrame: CGRect?
    public let shareURL: URL?
    public let externalURL: URL?
    public let externalActionTitle: String
    public let externalActionSystemImage: String
    public let onDismiss: (() -> Void)?
    public let imageLoader: PhotoViewerImageLoader?
    public let onLoadFailure: ((URL, any Error) -> Void)?
    public let sharesImage: Bool
    public let shareItems: ((PhotoViewerItem) -> [Any])?
    public let moreMenu: PhotoViewerMenuProvider?
    public let toolbar: PhotoViewerToolbarProvider?
    public let layout: PhotoViewerLayout?
    public let layoutProvider: PhotoViewerLayoutProvider?
    public let headerAppearance: PhotoViewerHeaderAppearance
    @State private var imagePipeline: PhotoImagePipeline

    @Environment(\.dismiss) private var environmentDismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chromeVisible = true
    @State private var chromeEntered = false
    @State private var dismissRequest = 0
    @State private var chromeBridge = PhotoViewerChromeBridge()

    public init(
        images: [URL],
        selection: Binding<Int>,
        title: String = "",
        headerStyle: PhotoViewerHeaderStyle = .photos,
        controls: PhotoViewerControls? = nil,
        sourceFrame: CGRect? = nil,
        shareURL: URL? = nil,
        externalURL: URL? = nil,
        externalActionTitle: String = "Open Original",
        externalActionSystemImage: String = "safari",
        onDismiss: (() -> Void)? = nil,
        imageLoader: PhotoViewerImageLoader? = nil,
        onLoadFailure: ((URL, any Error) -> Void)? = nil,
        sharesImage: Bool = false,
        shareItems: ((PhotoViewerItem) -> [Any])? = nil,
        moreMenu: PhotoViewerMenuProvider? = nil,
        toolbar: PhotoViewerToolbarProvider? = nil,
        layout: PhotoViewerLayout? = nil,
        layoutProvider: PhotoViewerLayoutProvider? = nil,
        headerAppearance: PhotoViewerHeaderAppearance = .init()
    ) {
        self.init(
            items: images.map { PhotoViewerItem(url: $0) }, selection: selection,
            title: title, headerStyle: headerStyle, controls: controls,
            sourceFrame: sourceFrame, shareURL: shareURL, externalURL: externalURL,
            externalActionTitle: externalActionTitle, externalActionSystemImage: externalActionSystemImage,
            onDismiss: onDismiss, imageLoader: imageLoader, onLoadFailure: onLoadFailure,
            sharesImage: sharesImage, shareItems: shareItems, moreMenu: moreMenu, toolbar: toolbar,
            layout: layout, layoutProvider: layoutProvider, headerAppearance: headerAppearance
        )
    }

    public init(
        items: [PhotoViewerItem],
        selection: Binding<Int>,
        title: String = "",
        headerStyle: PhotoViewerHeaderStyle = .photos,
        controls: PhotoViewerControls? = nil,
        sourceFrame: CGRect? = nil,
        shareURL: URL? = nil,
        externalURL: URL? = nil,
        externalActionTitle: String = "Open Original",
        externalActionSystemImage: String = "safari",
        onDismiss: (() -> Void)? = nil,
        imageLoader: PhotoViewerImageLoader? = nil,
        onLoadFailure: ((URL, any Error) -> Void)? = nil,
        sharesImage: Bool = false,
        shareItems: ((PhotoViewerItem) -> [Any])? = nil,
        moreMenu: PhotoViewerMenuProvider? = nil,
        toolbar: PhotoViewerToolbarProvider? = nil,
        layout: PhotoViewerLayout? = nil,
        layoutProvider: PhotoViewerLayoutProvider? = nil,
        headerAppearance: PhotoViewerHeaderAppearance = .init()
    ) {
        self.items = items
        self._selection = selection
        self.imageLoader = imageLoader
        self.onLoadFailure = onLoadFailure
        self.sharesImage = sharesImage
        self.shareItems = shareItems
        self.moreMenu = moreMenu
        self.toolbar = toolbar
        self.layout = layout
        self.layoutProvider = layoutProvider
        self.headerAppearance = headerAppearance
        self._imagePipeline = State(initialValue: imageLoader.map { PhotoImagePipeline(loader: $0) } ?? .shared)
        self.title = title
        self.headerStyle = headerStyle
        self.controls = controls ?? .photos(externalSystemImage: externalActionSystemImage)
        self.sourceFrame = sourceFrame
        self.shareURL = shareURL
        self.externalURL = externalURL
        self.externalActionTitle = externalActionTitle
        self.externalActionSystemImage = externalActionSystemImage
        self.onDismiss = onDismiss
    }

    public var body: some View {
        PhotoViewerHost(
            images: images,
            items: items,
            imagePipeline: imagePipeline,
            onLoadFailure: onLoadFailure,
            sharesImage: sharesImage,
            shareItems: shareItems,
            moreMenu: moreMenu,
            toolbar: toolbar,
            layout: layout,
            layoutProvider: layoutProvider,
            headerAppearance: headerAppearance,
            selection: $selection,
            title: title,
            headerStyle: headerStyle,
            controls: controls,
            shareURL: shareURL,
            externalURL: externalURL,
            externalActionTitle: externalActionTitle,
            externalActionSystemImage: externalActionSystemImage,
            sourceFrame: sourceFrame,
            chromeVisible: chromeEntered && chromeVisible,
            dismissRequest: dismissRequest,
            reduceMotion: reduceMotion,
            chromeBridge: chromeBridge,
            onEntranceCompleted: {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                    chromeEntered = true
                }
            },
            onSingleTap: toggleChrome,
            onDismissRequested: { dismissRequest &+= 1 },
            onDismissed: completeDismissal
        )
        .ignoresSafeArea()
        .presentationBackground(.clear)
        .accessibilityAction(.escape) { dismissRequest &+= 1 }
        .onChange(of: images) { _, images in
            selection = min(max(selection, 0), max(0, images.count - 1))
        }
    }

    /// Caches an already decoded source image for the opening transition.
    public static func prime(_ image: UIImage, for url: URL) {
        PhotoImagePipeline.shared.prime(image, for: url)
    }

    /// Loads and caches an image using the default loader, propagating any failure.
    @discardableResult
    public static func prime(_ url: URL) async throws -> UIImage {
        let image = try await PhotoImagePipeline.shared.image(for: url)
        try Task.checkCancellation()
        return image
    }

    private func toggleChrome() {
        if reduceMotion {
            chromeVisible.toggle()
        } else {
            withAnimation(.easeInOut(duration: 0.18)) {
                chromeVisible.toggle()
            }
        }
    }

    private func completeDismissal() {
        if let onDismiss {
            onDismiss()
        } else {
            environmentDismiss()
        }
    }
}

private struct PhotoViewerHost: UIViewControllerRepresentable {
    let images: [URL]
    let items: [PhotoViewerItem]
    let imagePipeline: PhotoImagePipeline
    let onLoadFailure: ((URL, any Error) -> Void)?
    let sharesImage: Bool
    let shareItems: ((PhotoViewerItem) -> [Any])?
    let moreMenu: PhotoViewerMenuProvider?
    let toolbar: PhotoViewerToolbarProvider?
    let layout: PhotoViewerLayout?
    let layoutProvider: PhotoViewerLayoutProvider?
    let headerAppearance: PhotoViewerHeaderAppearance
    @Binding var selection: Int
    let title: String
    let headerStyle: PhotoViewerHeaderStyle
    let controls: PhotoViewerControls
    let shareURL: URL?
    let externalURL: URL?
    let externalActionTitle: String
    let externalActionSystemImage: String
    let sourceFrame: CGRect?
    let chromeVisible: Bool
    let dismissRequest: Int
    let reduceMotion: Bool
    let chromeBridge: PhotoViewerChromeBridge
    let onEntranceCompleted: () -> Void
    let onSingleTap: () -> Void
    let onDismissRequested: () -> Void
    let onDismissed: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeUIViewController(context: Context) -> PhotoViewerNavigationController {
        let galleryController = PhotoViewerGalleryController()
        let navigationController = PhotoViewerNavigationController(
            galleryController: galleryController
        )
        context.coordinator.connect(
            to: galleryController.galleryView,
            galleryController: galleryController
        )
        context.coordinator.updateCallbacks(from: self)
        galleryController.galleryView.imagePipeline = imagePipeline
        galleryController.galleryView.onLoadFailure = onLoadFailure
        galleryController.galleryView.setMetadata(items)
        galleryController.updateBars(
            title: items.indices.contains(selection) ? items[selection].title ?? title : title,
            subtitle: items.indices.contains(selection) ? items[selection].subtitle : nil,
            headerStyle: headerStyle,
            controls: controls,
            selection: selection,
            imageCount: images.count,
            shareURL: shareURL,
            sharesImage: sharesImage,
            shareItems: shareItems.flatMap { provider in
                items.indices.contains(selection) ? { provider(items[selection]) } : nil
            },
            moreMenu: moreMenu.flatMap { provider in
                items.indices.contains(selection) ? { [weak galleryController] in provider(items[selection], galleryController?.galleryView.selectedImage) } : nil
            },
            toolbar: toolbar.flatMap { provider in
                items.indices.contains(selection) ? { [weak galleryController] in provider(items[selection], galleryController?.galleryView.selectedImage) } : nil
            },
            externalURL: externalURL,
            externalActionTitle: externalActionTitle,
            externalActionSystemImage: externalActionSystemImage,
            layout: layout, layoutProvider: layoutProvider, headerAppearance: headerAppearance,
            item: items.indices.contains(selection) ? items[selection] : nil
        )
        galleryController.galleryView.configure(
            images: images,
            selection: selection,
            sourceFrame: sourceFrame,
            chromeVisible: chromeVisible,
            dismissRequest: dismissRequest,
            reduceMotion: reduceMotion,
            chromeBridge: chromeBridge
        )
        chromeBridge.attach(
            navigationController: navigationController,
            navigationBar: navigationController.navigationBar
        )
        chromeBridge.setVisible(chromeVisible, animated: false)
        return navigationController
    }

    func updateUIViewController(
        _ navigationController: PhotoViewerNavigationController,
        context: Context
    ) {
        context.coordinator.updateCallbacks(from: self)
        let galleryController = navigationController.galleryController
        galleryController.galleryView.imagePipeline = imagePipeline
        galleryController.galleryView.onLoadFailure = onLoadFailure
        galleryController.galleryView.setMetadata(items)
        galleryController.updateBars(
            title: items.indices.contains(selection) ? items[selection].title ?? title : title,
            subtitle: items.indices.contains(selection) ? items[selection].subtitle : nil,
            headerStyle: headerStyle,
            controls: controls,
            selection: selection,
            imageCount: images.count,
            shareURL: shareURL,
            sharesImage: sharesImage,
            shareItems: shareItems.flatMap { provider in
                items.indices.contains(selection) ? { provider(items[selection]) } : nil
            },
            moreMenu: moreMenu.flatMap { provider in
                items.indices.contains(selection) ? { [weak galleryController] in provider(items[selection], galleryController?.galleryView.selectedImage) } : nil
            },
            toolbar: toolbar.flatMap { provider in
                items.indices.contains(selection) ? { [weak galleryController] in provider(items[selection], galleryController?.galleryView.selectedImage) } : nil
            },
            externalURL: externalURL,
            externalActionTitle: externalActionTitle,
            externalActionSystemImage: externalActionSystemImage,
            layout: layout, layoutProvider: layoutProvider, headerAppearance: headerAppearance,
            item: items.indices.contains(selection) ? items[selection] : nil
        )
        galleryController.galleryView.configure(
            images: images,
            selection: selection,
            sourceFrame: sourceFrame,
            chromeVisible: chromeVisible,
            dismissRequest: dismissRequest,
            reduceMotion: reduceMotion,
            chromeBridge: chromeBridge
        )
        chromeBridge.attach(
            navigationController: navigationController,
            navigationBar: navigationController.navigationBar
        )
        chromeBridge.setVisible(chromeVisible, animated: true)
    }

    static func dismantleUIViewController(
        _ navigationController: PhotoViewerNavigationController,
        coordinator: Coordinator
    ) {
        navigationController.galleryController.galleryView.prepareForRemoval()
        coordinator.chromeBridge?.detach(
            navigationController: navigationController,
            navigationBar: navigationController.navigationBar
        )
        coordinator.disconnect()
    }

    @MainActor
    final class Coordinator {
        private var selection: Binding<Int>
        private weak var view: PhotoViewerGalleryView?
        private weak var galleryController: PhotoViewerGalleryController?
        fileprivate weak var chromeBridge: PhotoViewerChromeBridge?
        private var onEntranceCompleted: () -> Void = {}
        private var onSingleTap: () -> Void = {}
        private var onDismissRequested: () -> Void = {}
        private var onDismissed: () -> Void = {}

        init(selection: Binding<Int>) {
            self.selection = selection
        }

        func connect(
            to view: PhotoViewerGalleryView,
            galleryController: PhotoViewerGalleryController
        ) {
            self.view = view
            self.galleryController = galleryController
            view.onImageLoaded = { [weak galleryController] in
                galleryController?.refreshSharing()
            }
            view.onSelectionChanged = { [weak self] index in
                guard let self, self.selection.wrappedValue != index else { return }
                self.selection.wrappedValue = index
            }
            view.onEntranceCompleted = { [weak self] in self?.onEntranceCompleted() }
            view.onSingleTap = { [weak self] in self?.onSingleTap() }
            view.onDismissed = { [weak self] in self?.onDismissed() }
            galleryController.onDismissRequested = { [weak self] in
                self?.onDismissRequested()
            }
        }

        func updateCallbacks(from representable: PhotoViewerHost) {
            selection = representable.$selection
            chromeBridge = representable.chromeBridge
            onEntranceCompleted = representable.onEntranceCompleted
            onSingleTap = representable.onSingleTap
            onDismissRequested = representable.onDismissRequested
            onDismissed = representable.onDismissed
        }

        func disconnect() {
            view?.onImageLoaded = nil
            view?.onLoadFailure = nil
            view?.onSelectionChanged = nil
            view?.onEntranceCompleted = nil
            view?.onSingleTap = nil
            view?.onDismissalInteractionChanged = nil
            view?.onDismissed = nil
            galleryController?.onDismissRequested = nil
            view = nil
            galleryController = nil
        }
    }
}

@MainActor
final class PhotoViewerChromeBridge {
    private weak var navigationController: PhotoViewerNavigationController?
    private weak var navigationBar: UIView?
    private var visible = false
    private var dismissalProgress: CGFloat = 0
    private var dismissalActive = false

    func attach(
        navigationController: PhotoViewerNavigationController,
        navigationBar: UIView
    ) {
        self.navigationController = navigationController
        self.navigationBar = navigationBar
        apply()
    }

    func detach(
        navigationController: PhotoViewerNavigationController,
        navigationBar: UIView
    ) {
        if self.navigationController === navigationController {
            self.navigationController = nil
        }
        if self.navigationBar === navigationBar { self.navigationBar = nil }
    }

    func setVisible(_ visible: Bool, animated: Bool) {
        self.visible = visible
        if visible {
            navigationController?.prepareNavigationBarForReveal()
        }
        if !dismissalActive {
            navigationController?.setFooterVisible(visible, animated: animated)
        }
        let changes = { self.apply() }
        if animated {
            UIView.animate(withDuration: 0.16, animations: changes)
        } else {
            changes()
        }
    }

    func setDismissal(active: Bool, progress: CGFloat) {
        let activeChanged = dismissalActive != active
        if activeChanged && active {
            navigationController?.beginInteractiveFooterFade()
        }
        dismissalActive = active
        dismissalProgress = progress
        apply()
        if activeChanged && !active {
            navigationController?.endInteractiveFooterFade(visible: visible)
        }
    }

    private func apply() {
        let progress = min(max(dismissalProgress, 0), 1)
        let alpha = visible ? 1 - progress : 0
        let interactive = visible && !dismissalActive
        navigationBar?.alpha = alpha
        navigationBar?.isUserInteractionEnabled = interactive
        if dismissalActive {
            navigationController?.setInteractiveFooterAlpha(alpha)
        }
    }
}

final class PhotoViewerNavigationController: UINavigationController {
    let galleryController: PhotoViewerGalleryController
    private weak var footerPresentationView: UIView?

    init(galleryController: PhotoViewerGalleryController) {
        self.galleryController = galleryController
        super.init(rootViewController: galleryController)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()

        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .clear
        navigationBar.barStyle = .black
        navigationBar.tintColor = .white
        navigationBar.isTranslucent = true
        let navigationAppearance = UINavigationBarAppearance()
        navigationAppearance.configureWithTransparentBackground()
        navigationAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        if #available(iOS 26.0, *) {
            navigationAppearance.subtitleTextAttributes = [
                .foregroundColor: UIColor.white.withAlphaComponent(0.62)
            ]
        }
        navigationBar.standardAppearance = navigationAppearance
        navigationBar.scrollEdgeAppearance = navigationAppearance
        navigationBar.compactAppearance = navigationAppearance

        toolbar.barStyle = .black
        toolbar.tintColor = .white
        toolbar.isTranslucent = true
        let toolbarAppearance = UIToolbarAppearance()
        toolbarAppearance.configureWithTransparentBackground()
        toolbar.standardAppearance = toolbarAppearance
        toolbar.compactAppearance = toolbarAppearance
        setNavigationBarHidden(true, animated: false)
        setToolbarHidden(true, animated: false)
    }

    func prepareNavigationBarForReveal() {
        guard galleryController.hasNavigationContents else {
            setNavigationBarHidden(true, animated: false)
            return
        }
        guard isNavigationBarHidden else { return }
        navigationBar.alpha = 0
        setNavigationBarHidden(false, animated: false)
        view.layoutIfNeeded()
    }

    func setFooterVisible(_ visible: Bool, animated: Bool) {
        footerPresentationView?.alpha = 1
        footerPresentationView?.isUserInteractionEnabled = true
        footerPresentationView = nil
        let shouldShow = visible && !(galleryController.toolbarItems?.isEmpty ?? true)
        guard isToolbarHidden == shouldShow else { return }
        setToolbarHidden(!shouldShow, animated: animated)
    }

    func beginInteractiveFooterFade() {
        view.layoutIfNeeded()
        footerPresentationView = findFooterPresentationView() ?? toolbar
        footerPresentationView?.alpha = 1
        footerPresentationView?.isUserInteractionEnabled = false
    }

    func setInteractiveFooterAlpha(_ alpha: CGFloat) {
        guard let footerPresentationView else { return }
        footerPresentationView.alpha = min(max(alpha, 0), 1)
    }

    func endInteractiveFooterFade(visible: Bool) {
        let shouldShow = visible && !(galleryController.toolbarItems?.isEmpty ?? true)
        footerPresentationView?.alpha = shouldShow ? 1 : 0
        footerPresentationView?.isUserInteractionEnabled = shouldShow
        if !shouldShow {
            setToolbarHidden(true, animated: false)
            footerPresentationView?.alpha = 1
        }
        footerPresentationView = nil
    }

    private func findFooterPresentationView() -> UIView? {
        // Resolve the toolbar's presentation container by geometry so its
        // opacity follows the dismissal gesture.
        let footerBand = CGRect(
            x: view.bounds.minX,
            y: view.bounds.maxY - 140,
            width: view.bounds.width,
            height: 140
        )
        var best: (view: UIView, score: Int)?

        for candidate in view.subviews {
            guard candidate !== navigationBar,
                  candidate !== toolbar,
                  !galleryController.view.isDescendant(of: candidate),
                  !candidate.isHidden,
                  candidate.alpha > 0.01
            else { continue }

            let score = footerPresentationScore(in: candidate, footerBand: footerBand)
            if score > (best?.score ?? 0) {
                best = (candidate, score)
            }
        }
        return best?.view
    }

    private func footerPresentationScore(in root: UIView, footerBand: CGRect) -> Int {
        var score = 0
        var stack = [root]
        while let candidate = stack.popLast() {
            stack.append(contentsOf: candidate.subviews)
            guard candidate !== root,
                  !candidate.isHidden,
                  candidate.alpha > 0.01
            else { continue }
            let frame = view.convert(candidate.bounds, from: candidate)
            guard frame.intersects(footerBand),
                  frame.width >= 24,
                  frame.height >= 24,
                  frame.height <= 80
            else { continue }
            score += candidate.subviews.isEmpty ? 2 : 1
        }
        return score
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

final class PhotoViewerGalleryController: UIViewController {
    let galleryView = PhotoViewerGalleryView()
    var onDismissRequested: (() -> Void)?

    private let titleSubtitleView = PhotoViewerTitleSubtitleView()
    private lazy var glassTitleButton: UIButton = {
        let button = UIButton(type: .custom)
        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.buttonSize = .medium
            configuration.titleAlignment = .center
            configuration.titleLineBreakMode = .byTruncatingMiddle
            configuration.subtitleLineBreakMode = .byTruncatingMiddle
            configuration.baseForegroundColor = .white
            button.configuration = configuration
        }
        button.isUserInteractionEnabled = false
        button.isAccessibilityElement = true
        button.accessibilityTraits = .header
        return button
    }()
    private var configuredLayout: PhotoViewerLayout?
    private var layoutProvider: PhotoViewerLayoutProvider?
    private var headerAppearance = PhotoViewerHeaderAppearance()
    private struct HeaderState: Equatable {
        var title: String
        var subtitle: String
        var style: PhotoViewerHeaderStyle
        var appearance: PhotoViewerHeaderAppearance
        var traits: UITraitCollection
    }
    private var appliedHeaderState: HeaderState?
    private var nativeBarItems: [String: (kind: String, item: UIBarButtonItem)] = [:]
    private var selectedItem: PhotoViewerItem?
    private var selection = 0
    private var imageCount = 0
    private var activeTitle = ""
    private var activeSubtitle = ""
    private var activeHeaderStyle = PhotoViewerHeaderStyle.photos
    private var overlayController: UIViewController?
    private lazy var titleHeightConstraint = glassTitleButton.heightAnchor.constraint(equalToConstant: 44)
    private lazy var titleWidthConstraint = glassTitleButton.widthAnchor.constraint(lessThanOrEqualToConstant: 250)

    var hasNavigationContents: Bool {
        !(navigationItem.leftBarButtonItems?.isEmpty ?? true)
            || !(navigationItem.rightBarButtonItems?.isEmpty ?? true)
            || navigationItem.titleView != nil || !(navigationItem.title?.isEmpty ?? true)
    }

    private var shareURL: URL?
    private var sharesImage = false
    private var shareItems: (() -> [Any])?
    private var menuProvider: (() -> UIMenu?)?
    private var toolbarProvider: (() -> PhotoViewerToolbar)?
    private var activeControls = PhotoViewerControls()
    private var externalURL: URL?
    private var externalActionTitle = "Open Original"
    private var externalActionSystemImage = "safari"

    override func loadView() {
        view = galleryView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        edgesForExtendedLayout = .all
        extendedLayoutIncludesOpaqueBars = true
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) {
            (controller: PhotoViewerGalleryController, _: UITraitCollection) in
            controller.applyLayout()
        }
    }

    func updateBars(
        title: String,
        subtitle: String? = nil,
        headerStyle: PhotoViewerHeaderStyle,
        controls: PhotoViewerControls,
        selection: Int,
        imageCount: Int,
        shareURL: URL?,
        sharesImage: Bool,
        shareItems: (() -> [Any])?,
        moreMenu: (() -> UIMenu?)? = nil,
        toolbar: (() -> PhotoViewerToolbar)? = nil,
        externalURL: URL?,
        externalActionTitle: String,
        externalActionSystemImage: String,
        layout: PhotoViewerLayout? = nil,
        layoutProvider: PhotoViewerLayoutProvider? = nil,
        headerAppearance: PhotoViewerHeaderAppearance = .init(),
        item: PhotoViewerItem? = nil
    ) {
        self.configuredLayout = layout
        self.layoutProvider = layoutProvider
        self.headerAppearance = headerAppearance
        self.selectedItem = item
        self.selection = selection
        self.imageCount = imageCount
        self.activeTitle = title
        self.activeSubtitle = subtitle ?? ""
        self.activeHeaderStyle = headerStyle
        self.shareURL = shareURL
        self.sharesImage = sharesImage
        self.shareItems = shareItems
        self.menuProvider = moreMenu
        self.toolbarProvider = toolbar
        activeControls = controls
        self.externalURL = externalURL
        self.externalActionTitle = externalActionTitle
        self.externalActionSystemImage = externalActionSystemImage
        applyLayout()
    }

    private var sharingConfigured: Bool { shareURL != nil || sharesImage || shareItems != nil }
    private var sharingEnabled: Bool { shareItems != nil || shareURL != nil || (sharesImage && galleryView.selectedImage != nil) }

    private func applyLayout() {
        let context = PhotoViewerContext(
            item: selectedItem, image: galleryView.selectedImage, selection: selection, imageCount: imageCount,
            canShare: sharingEnabled, canOpenOriginal: externalURL != nil,
            share: { [weak self] in self?.sharePhoto(nil) },
            dismiss: { [weak self] in self?.onDismissRequested?() },
            openOriginal: { [weak self] in self?.openExternalURL() }
        )
        let layout: PhotoViewerLayout
        if let provided = layoutProvider?(context) { layout = provided }
        else if let configuredLayout { layout = configuredLayout }
        else if let custom = toolbarProvider?() {
            layout = PhotoViewerLayout(leadingNavigationItems: [.close], trailingNavigationItems: [.more],
                toolbarItems: [.share, .flexibleSpace] + custom.centerItems.map { .custom($0) }
                    + [.flexibleSpace] + custom.trailingItems.map { .custom($0) } + [.openOriginal])
        } else { layout = .photos }
        let menu = menuProvider?()
        let leading = resolve(layout.leadingNavigationItems, menu: menu, placement: "leading")
        let trailing = resolve(layout.trailingNavigationItems, menu: menu, placement: "trailing")
        let bottom = resolve(layout.toolbarItems, menu: menu, placement: "bottom")
        if !sameItems(navigationItem.leftBarButtonItems, leading) { navigationItem.leftBarButtonItems = leading }
        if !sameItems(navigationItem.rightBarButtonItems, trailing) { navigationItem.rightBarButtonItems = trailing }
        if !sameItems(toolbarItems, bottom) { setToolbarItems(bottom, animated: false) }
        if layout.showsHeader && activeControls.showsHeader {
            if let titleView = layout.titleView {
                appliedHeaderState = nil
                if navigationItem.title != nil { navigationItem.title = nil }
                if #available(iOS 26.0, *), navigationItem.subtitle != nil { navigationItem.subtitle = nil }
                if navigationItem.titleView !== titleView { navigationItem.titleView = titleView }
            } else if !activeTitle.isEmpty || !activeSubtitle.isEmpty {
                updateHeader(title: activeTitle, subtitle: activeSubtitle, style: activeHeaderStyle)
            } else { clearHeader() }
        } else { clearHeader() }
        let currentPosition = imageCount == 0 ? 0 : selection + 1
        galleryView.setPositionLabel(text: "\(currentPosition) of \(imageCount)",
            accessibilityLabel: "Photo \(currentPosition) of \(imageCount)",
            visible: layout.showsPositionLabel ?? activeControls.showsPositionLabel)
        galleryView.configureAccessories(showsFilmstrip: layout.showsFilmstrip, showsCaption: layout.showsCaption,
            reservesToolbar: !bottom.isEmpty, bottomInset: layout.accessoryBottomInset)
        setOverlay(layout.overlayController)
    }

    private func clearHeader() {
        appliedHeaderState = nil
        if navigationItem.titleView != nil { navigationItem.titleView = nil }
        if navigationItem.title != nil { navigationItem.title = nil }
        if #available(iOS 26.0, *), navigationItem.subtitle != nil { navigationItem.subtitle = nil }
    }

    private func sameItems(_ current: [UIBarButtonItem]?, _ next: [UIBarButtonItem]) -> Bool {
        let current = current ?? []
        return current.count == next.count && zip(current, next).allSatisfy { $0 === $1 }
    }

    private func nativeItem(at slot: String, kind: String, make: () -> UIBarButtonItem) -> UIBarButtonItem {
        if let cached = nativeBarItems[slot], cached.kind == kind { return cached.item }
        let item = make()
        nativeBarItems[slot] = (kind, item)
        return item
    }

    private func resolve(_ descriptors: [PhotoViewerBarItem], menu: UIMenu?, placement: String) -> [UIBarButtonItem] {
        var hasAction = false
        let result = descriptors.enumerated().compactMap { index, descriptor -> UIBarButtonItem? in
            let slot = "\(placement)-\(index)"
            let item: UIBarButtonItem
            switch descriptor {
            case .flexibleSpace: return nativeItem(at: slot, kind: "flexible") { UIBarButtonItem(systemItem: .flexibleSpace) }
            case .fixedSpace(let width):
                let space = nativeItem(at: slot, kind: "fixed") { UIBarButtonItem(systemItem: .fixedSpace) }
                if space.width != max(0, width) { space.width = max(0, width) }
                return space
            case .custom(let custom): hasAction = true; return custom
            case .close:
                guard let symbol = activeControls.closeSystemImage else { return nil }
                item = nativeItem(at: slot, kind: "close-\(symbol)") {
                    UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: self, action: #selector(closeViewer))
                }
                if item.accessibilityLabel != "Close photos" { item.accessibilityLabel = "Close photos" }
            case .share:
                guard sharingConfigured, let symbol = activeControls.shareSystemImage else { return nil }
                item = nativeItem(at: slot, kind: "share-\(symbol)") {
                    UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: self, action: #selector(sharePhoto(_:)))
                }
                if item.accessibilityLabel != "Share photo" { item.accessibilityLabel = "Share photo" }
                if item.isEnabled != sharingEnabled { item.isEnabled = sharingEnabled }
            case .more:
                guard let menu, !menu.children.isEmpty, let symbol = activeControls.moreSystemImage else { return nil }
                item = nativeItem(at: slot, kind: "more-\(symbol)") {
                    UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: nil, action: nil)
                }
                if item.menu !== menu { item.menu = menu }
                if item.accessibilityLabel != "More photo actions" { item.accessibilityLabel = "More photo actions" }
            case .openOriginal:
                guard externalURL != nil, let symbol = activeControls.externalSystemImage else { return nil }
                item = nativeItem(at: slot, kind: "original-\(symbol)") {
                    UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: self, action: #selector(openExternalURL))
                }
                if item.accessibilityLabel != externalActionTitle { item.accessibilityLabel = externalActionTitle }
            }
            if item.tintColor != .white { item.tintColor = .white }
            hasAction = true
            return item
        }
        return hasAction ? result : []
    }

    private func setOverlay(_ controller: UIViewController?) {
        guard overlayController !== controller else { return }
        overlayController?.willMove(toParent: nil)
        overlayController?.view.removeFromSuperview()
        overlayController?.removeFromParent()
        overlayController = controller
        guard let controller else { return }
        addChild(controller)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        galleryView.customChromeContainer.addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: galleryView.customChromeContainer.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: galleryView.customChromeContainer.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: galleryView.customChromeContainer.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: galleryView.customChromeContainer.bottomAnchor)
        ])
        controller.didMove(toParent: self)
    }

    private func updateHeader(
        title: String,
        subtitle: String,
        style: PhotoViewerHeaderStyle
    ) {
        let state = HeaderState(title: title, subtitle: subtitle, style: style,
                                appearance: headerAppearance, traits: traitCollection)
        guard state != appliedHeaderState else { return }
        appliedHeaderState = state
        // New text transformers invalidate the glass button even when its text
        // is unchanged. Avoid feeding that layout invalidation back into SwiftUI.
        if #available(iOS 26.0, *) {
            switch style {
            case .photos:
                navigationItem.title = nil
                navigationItem.subtitle = nil
                navigationItem.titleView = glassTitleButton

                var configuration = glassTitleButton.configuration ?? .glass()
                configuration.title = title
                configuration.subtitle = subtitle.isEmpty ? nil : subtitle
                let titleFont = headerAppearance.font(headerAppearance.titleFont, style: .headline, traits: traitCollection)
                let subtitleFont = headerAppearance.font(headerAppearance.subtitleFont, style: .subheadline, traits: traitCollection)
                let titleColor = headerAppearance.titleColor
                let subtitleColor = headerAppearance.subtitleColor
                configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                    var attributes = attributes
                    if let titleFont { attributes.font = titleFont }
                    if let titleColor { attributes.foregroundColor = titleColor }
                    return attributes
                }
                configuration.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                    var attributes = attributes
                    if let subtitleFont { attributes.font = subtitleFont }
                    if let subtitleColor { attributes.foregroundColor = subtitleColor }
                    return attributes
                }
                titleHeightConstraint.isActive = true
                titleWidthConstraint.isActive = true
                titleWidthConstraint.constant = max(44, headerAppearance.maximumWidth)
                titleHeightConstraint.constant = titleFont == nil && subtitleFont == nil ? 44
                    : max(44, (titleFont ?? .preferredFont(forTextStyle: .headline)).lineHeight
                        + (subtitle.isEmpty ? 0 : (subtitleFont ?? .preferredFont(forTextStyle: .subheadline)).lineHeight) + 8)
                glassTitleButton.configuration = configuration
                glassTitleButton.accessibilityLabel = [title, subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
            case .system:
                navigationItem.titleView = nil
                navigationItem.title = title
                navigationItem.subtitle = subtitle.isEmpty ? nil : subtitle
                if let bar = navigationController?.navigationBar {
                    let appearance = bar.standardAppearance.copy()
                    var titleAttributes: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.white]
                    if let font = headerAppearance.font(headerAppearance.titleFont, style: .headline, traits: traitCollection) { titleAttributes[.font] = font }
                    if let color = headerAppearance.titleColor { titleAttributes[.foregroundColor] = color }
                    appearance.titleTextAttributes = titleAttributes
                    var subtitleAttributes: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.white.withAlphaComponent(0.62)]
                    if let font = headerAppearance.font(headerAppearance.subtitleFont, style: .subheadline, traits: traitCollection) { subtitleAttributes[.font] = font }
                    if let color = headerAppearance.subtitleColor { subtitleAttributes[.foregroundColor] = color }
                    appearance.subtitleTextAttributes = subtitleAttributes
                    bar.standardAppearance = appearance
                    bar.scrollEdgeAppearance = appearance
                    bar.compactAppearance = appearance
                }
            }
        } else {
            navigationItem.title = nil
            navigationItem.titleView = titleSubtitleView
            titleSubtitleView.update(title: title, subtitle: subtitle, appearance: headerAppearance)
        }
    }

    @objc private func closeViewer() {
        onDismissRequested?()
    }

    override func accessibilityPerformEscape() -> Bool {
        onDismissRequested?()
        return true
    }

    func activityItems() -> [Any] {
        if let shareItems { return shareItems() }
        if sharesImage, let image = galleryView.selectedImage { return [image] }
        if let shareURL { return [shareURL] }
        return []
    }

    @objc private func sharePhoto(_ sender: UIBarButtonItem?) {
        let items = activityItems()
        guard !items.isEmpty else { return }
        let activityController = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )
        if let sender { activityController.popoverPresentationController?.barButtonItem = sender }
        else {
            activityController.popoverPresentationController?.sourceView = galleryView
            activityController.popoverPresentationController?.sourceRect = CGRect(x: galleryView.bounds.midX, y: galleryView.bounds.midY, width: 1, height: 1)
        }
        present(activityController, animated: true)
    }

    @objc private func openExternalURL() {
        guard let externalURL else { return }
        UIApplication.shared.open(externalURL)
    }

    func refreshSharing() { applyLayout() }

}

private final class PhotoViewerTitleSubtitleView: UIView {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var maximumWidth: CGFloat = 250
    private lazy var widthLimit = widthAnchor.constraint(lessThanOrEqualToConstant: 250)
    private lazy var stack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])

    override init(frame: CGRect) {
        super.init(frame: frame)
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 1
        stack.isUserInteractionEnabled = false
        titleLabel.font = .preferredFont(forTextStyle: .subheadline)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.font = .preferredFont(forTextStyle: .caption2)
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center

        addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            widthLimit
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(title: String, subtitle: String, appearance: PhotoViewerHeaderAppearance) {
        maximumWidth = max(44, appearance.maximumWidth)
        widthLimit.constant = maximumWidth
        titleLabel.font = appearance.font(appearance.titleFont, style: .subheadline, traits: traitCollection) ?? .preferredFont(forTextStyle: .subheadline)
        subtitleLabel.font = appearance.font(appearance.subtitleFont, style: .caption2, traits: traitCollection) ?? .preferredFont(forTextStyle: .caption2)
        titleLabel.textColor = appearance.titleColor ?? .white
        subtitleLabel.textColor = appearance.subtitleColor ?? .secondaryLabel
        titleLabel.text = title
        subtitleLabel.text = subtitle
        accessibilityLabel = "\(title), \(subtitle)"
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: CGSize {
        let size = stack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        return CGSize(width: min(maximumWidth, size.width), height: size.height)
    }
}

@MainActor
private final class PhotoViewerDismissalTransition {
    let snapshot: UIImageView
    let initialBounds: CGRect
    let initialCenter: CGPoint
    private let reduceMotion: Bool
    private(set) var animator: UIViewPropertyAnimator?
    private(set) var interactionProgress: CGFloat = 0

    init(snapshot: UIImageView, reduceMotion: Bool) {
        self.snapshot = snapshot
        self.reduceMotion = reduceMotion
        initialBounds = snapshot.bounds
        initialCenter = snapshot.center
    }

    func update(interactionProgress: CGFloat) {
        self.interactionProgress = interactionProgress
    }

    func resume(
        bounds: CGRect,
        center: CGPoint,
        cornerRadius: CGFloat,
        alpha: CGFloat,
        initialVelocity: CGVector = .zero,
        alongside: @escaping () -> Void,
        completion: @escaping () -> Void
    ) -> UIViewPropertyAnimator {
        let duration = reduceMotion ? 0.01 : 0.30
        let animator: UIViewPropertyAnimator
        if !reduceMotion,
           abs(initialVelocity.dx) > 0.001 || abs(initialVelocity.dy) > 0.001 {
            let timing = UISpringTimingParameters(
                dampingRatio: 1,
                initialVelocity: initialVelocity
            )
            animator = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
        } else {
            animator = UIViewPropertyAnimator(duration: duration, dampingRatio: 1)
        }
        self.animator = animator
        animator.addAnimations {
            self.snapshot.transform = .identity
            self.snapshot.bounds = bounds
            self.snapshot.center = center
            self.snapshot.layer.cornerRadius = cornerRadius
            self.snapshot.alpha = alpha
            alongside()
        }
        animator.addCompletion { _ in completion() }
        animator.startAnimation()
        return animator
    }

    func stop() {
        animator?.stopAnimation(true)
        snapshot.removeFromSuperview()
    }
}

@MainActor
private final class PhotosStylePagingScrollView: UIScrollView {
    private let verticalSwipeBias: CGFloat = 1 / tan(.pi / 6)

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer {
            let velocity = panGestureRecognizer.velocity(in: self)
            let translation = panGestureRecognizer.translation(in: self)
            let intent = hypot(velocity.x, velocity.y) > 1 ? velocity : translation
            if abs(intent.y) > abs(intent.x) * verticalSwipeBias {
                return false
            }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

private final class PhotoViewerOverlayContainer: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

private func accessoryDismissalAlpha(progress: CGFloat) -> CGFloat {
    // Fade footer accessories out early, independently of the navigation controls.
    1 - min(max(progress / 0.35, 0), 1)
}

@MainActor
final class PhotoViewerGalleryView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onSelectionChanged: ((Int) -> Void)?
    var onEntranceCompleted: (() -> Void)?
    var onSingleTap: (() -> Void)?
    var onDismissalInteractionChanged: ((Bool) -> Void)?
    var onDismissed: (() -> Void)?
    var onLoadFailure: ((URL, any Error) -> Void)?
    var onImageLoaded: (() -> Void)?
    var imagePipeline = PhotoImagePipeline.shared
    private var items: [PhotoViewerItem] = []
    var selectedImage: UIImage? { currentPage?.image }
    private let captionLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .white
        label.numberOfLines = 3
        label.textAlignment = .center
        return label
    }()

    let customChromeContainer: UIView = PhotoViewerOverlayContainer()
    private var filmstripEnabled = true
    private var captionEnabled = true
    private var reservesBottomToolbar = true
    private var accessoryBottomInset: CGFloat = 0
    private let backdropView = UIView()
    private let pagingScrollView = PhotosStylePagingScrollView()
    private let scrubber = PhotoViewerFilmstripView()
    private let positionLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .white
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.isAccessibilityElement = true
        label.accessibilityTraits = .staticText
        label.alpha = 0
        return label
    }()
    private var pages: [Int: PhotoViewerPageView] = [:]
    private var loadTasks: [Int: Task<Void, Never>] = [:]
    private var images: [URL] = []
    private var selectedIndex = 0
    private var sourceFrame: CGRect?
    private var chromeVisible = true
    private var reduceMotion = false
    private var lastDismissRequest = 0
    private var entranceStarted = false
    private var entranceCompleted = false
    private var loadingEntranceTask: Task<Void, Never>?
    private var isDismissing = false
    private var edgeDismissalActive = false
    private var isLayingOut = false
    private var scrubberIsDriving = false
    private var pendingPageIndex: Int?
    private weak var interactiveDismissalPage: PhotoViewerPageView?
    private var dismissalTransition: PhotoViewerDismissalTransition?
    private var interactiveDismissalTargetOffset: CGPoint?
    private var interactiveDismissalSettlingIndex: Int?
    private var currentAnimator: UIViewPropertyAnimator?
    private var transitionImageView: UIImageView?
    private weak var chromeBridge: PhotoViewerChromeBridge?
    private var initialDismissTouch = CGPoint.zero
    private var dismissalDirectionIsDown = false
    private var dismissalDirectionExtremeY: CGFloat = 0
    private var initialPinchCentroid = CGPoint.zero
    private var pinchDirectionIsInward = false
    private var pinchDirectionExtremeScale: CGFloat = 1
    private var positionLabelEnabled = false
    private var positionLabelDismissalProgress: CGFloat = 0
    private let verticalSwipeBias: CGFloat = 1 / tan(.pi / 6)
    private var interpageSpacing: CGFloat {
        traitCollection.userInterfaceIdiom == .pad ? 100 : 40
    }

    private lazy var dismissalPan: UIPanGestureRecognizer = {
        let recognizer = UIPanGestureRecognizer(
            target: self,
            action: #selector(handleDismissalPan(_:))
        )
        recognizer.delegate = self
        recognizer.cancelsTouchesInView = false
        recognizer.maximumNumberOfTouches = 1
        return recognizer
    }()

    private lazy var edgeDismissalPan: UIScreenEdgePanGestureRecognizer = {
        let recognizer = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(handleEdgeDismissal(_:)))
        recognizer.edges = .left
        recognizer.delegate = self
        return recognizer
    }()

    private lazy var dismissalPinch: UIPinchGestureRecognizer = {
        let recognizer = UIPinchGestureRecognizer(
            target: self,
            action: #selector(handleDismissalPinch(_:))
        )
        recognizer.delegate = self
        recognizer.cancelsTouchesInView = false
        return recognizer
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true

        backdropView.backgroundColor = .black
        backdropView.alpha = 0
        addSubview(backdropView)

        pagingScrollView.delegate = self
        pagingScrollView.backgroundColor = .clear
        pagingScrollView.showsHorizontalScrollIndicator = false
        pagingScrollView.showsVerticalScrollIndicator = false
        pagingScrollView.isPagingEnabled = true
        pagingScrollView.decelerationRate = .fast
        pagingScrollView.isDirectionalLockEnabled = true
        pagingScrollView.alwaysBounceHorizontal = true
        pagingScrollView.contentInsetAdjustmentBehavior = .never
        addSubview(pagingScrollView)

        scrubber.alpha = 0
        scrubber.onSelectionChanged = { [weak self] index in
            self?.selectFromScrubber(index)
        }
        addSubview(scrubber)
        addSubview(positionLabel)
        addSubview(captionLabel)
        customChromeContainer.backgroundColor = .clear
        customChromeContainer.alpha = 0
        addSubview(customChromeContainer)
        pagingScrollView.addGestureRecognizer(dismissalPan)
        pagingScrollView.addGestureRecognizer(dismissalPinch)
        addGestureRecognizer(edgeDismissalPan)
        pagingScrollView.panGestureRecognizer.require(toFail: edgeDismissalPan)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        setNeedsLayout()
        layoutIfNeeded()
        startEntranceIfPossible()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        isLayingOut = true
        let dismissalEdge: UIRectEdge = effectiveUserInterfaceLayoutDirection == .rightToLeft ? .right : .left
        if edgeDismissalPan.edges != dismissalEdge { edgeDismissalPan.edges = dismissalEdge }
        backdropView.frame = bounds
        customChromeContainer.frame = bounds
        let stride = pageStride
        // Native paging advances by the scroll view's bounds width. Include
        // the photo gutter in that width, while this view clips to the canvas.
        pagingScrollView.frame = CGRect(x: 0, y: 0, width: stride, height: bounds.height)
        for (index, page) in pages {
            page.frame = CGRect(x: CGFloat(index) * stride, y: 0, width: bounds.width, height: bounds.height)
        }
        pagingScrollView.contentSize = CGSize(
            width: max(stride, CGFloat(images.count) * stride),
            height: bounds.height
        )
        if !pagingScrollView.isDragging,
           !pagingScrollView.isDecelerating,
           pendingPageIndex == nil,
           !scrubberIsDriving,
           interactiveDismissalPage == nil {
            pagingScrollView.contentOffset = CGPoint(x: CGFloat(selectedIndex) * stride, y: 0)
        }
        let deviceBottomInset = max(window?.safeAreaInsets.bottom ?? safeAreaInsets.bottom, 12)
        let footerControlHeight: CGFloat
        let footerSafeAreaOverlap: CGFloat
        let filmstripGap: CGFloat
        if #available(iOS 26.0, *) {
            footerControlHeight = 48
            footerSafeAreaOverlap = 6
            filmstripGap = 18
        } else {
            footerControlHeight = 44
            footerSafeAreaOverlap = 0
            filmstripGap = 8
        }
        // A navigation controller adds its toolbar to this view's safe area
        // after presentation and selection updates. Use the window's device
        // inset so those bar updates cannot move the filmstrip or caption.
        let footerTop = bounds.height - deviceBottomInset
            - (reservesBottomToolbar ? footerControlHeight - footerSafeAreaOverlap : 0) - accessoryBottomInset
        // Stack only the accessories that have content. Temporary chrome fades
        // keep their geometry; missing or explicitly hidden elements do not.
        let showStrip = filmstripEnabled && images.count > 1
        let showCount = positionLabelEnabled && images.count > 1
        let showCaption = hasCaption
        if scrubber.isHidden == showStrip { scrubber.isHidden = !showStrip }
        if positionLabel.isHidden == showCount { positionLabel.isHidden = !showCount }
        if captionLabel.isHidden == showCaption { captionLabel.isHidden = !showCaption }
        var bottom = footerTop - filmstripGap
        if showCount {
            let height = ceil(positionLabel.font.lineHeight)
            positionLabel.frame = CGRect(x: 0, y: bottom - height, width: bounds.width, height: height)
            bottom = positionLabel.frame.minY
        } else { positionLabel.frame = .zero }
        if showStrip {
            if showCount { bottom -= 10 }
            scrubber.frame = CGRect(x: 4, y: bottom - 32, width: max(0, bounds.width - 8), height: 32)
            bottom = scrubber.frame.minY
        } else { scrubber.frame = .zero }
        if showCaption {
            if showStrip || showCount { bottom -= 16 }
            let width = max(0, bounds.width - 40)
            let size = captionLabel.sizeThatFits(CGSize(width: width, height: 120))
            captionLabel.frame = CGRect(x: 20, y: bottom - size.height, width: width, height: size.height)
        } else { captionLabel.frame = .zero }
        isLayingOut = false
        updatePagingParallax()
        startEntranceIfPossible()
    }

    private var hasCaption: Bool {
        captionEnabled && !(captionLabel.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func configureAccessories(showsFilmstrip: Bool, showsCaption: Bool, reservesToolbar: Bool, bottomInset: CGFloat) {
        let inset = max(0, bottomInset)
        guard filmstripEnabled != showsFilmstrip || captionEnabled != showsCaption
            || reservesBottomToolbar != reservesToolbar || accessoryBottomInset != inset else { return }
        filmstripEnabled = showsFilmstrip
        captionEnabled = showsCaption
        reservesBottomToolbar = reservesToolbar
        accessoryBottomInset = inset
        setNeedsLayout()
        updatePositionLabelAlpha(animated: false)
    }

    func setPositionLabel(text: String, accessibilityLabel: String, visible: Bool) {
        if positionLabel.text != text { positionLabel.text = text }
        if positionLabel.accessibilityLabel != accessibilityLabel { positionLabel.accessibilityLabel = accessibilityLabel }
        if positionLabelEnabled != visible { setNeedsLayout() }
        positionLabelEnabled = visible
        updatePositionLabelAlpha(animated: false)
    }

    func setMetadata(_ items: [PhotoViewerItem]) {
        guard self.items != items else { return }
        self.items = items
        updateMetadata()
    }

    private func updateMetadata() {
        let item = items.indices.contains(selectedIndex) ? items[selectedIndex] : nil
        captionLabel.text = item?.caption
        for (index, page) in pages {
            page.zoomView.accessibilityLabel = items.indices.contains(index)
                ? items[index].accessibilityLabel ?? items[index].caption ?? "Photo \(index + 1) of \(images.count)"
                : "Photo \(index + 1) of \(images.count)"
        }
        scrubber.setAccessibilityLabels(items.map { $0.accessibilityLabel ?? $0.caption })
        setNeedsLayout()
    }

    func configure(
        images: [URL],
        selection: Int,
        sourceFrame: CGRect?,
        chromeVisible: Bool,
        dismissRequest: Int,
        reduceMotion: Bool,
        chromeBridge: PhotoViewerChromeBridge
    ) {
        self.sourceFrame = sourceFrame
        self.chromeVisible = chromeVisible
        self.reduceMotion = reduceMotion
        updatePagingParallax()
        self.chromeBridge = chromeBridge

        if self.images != images {
            rebuildPages(images: images, selection: selection)
        }
        // UIKit remains the sole selection and motion owner while presented.
        // Its settled page is published to SwiftUI, but reflecting a stale
        // binding back during deceleration can replay the previous index and
        // reverse a short swipe. A changed image collection rebuilds from the
        // current binding above, which is the only external reset needed.

        scrubber.setChromeVisible(
            entranceCompleted && chromeVisible && !currentPageIsZoomed && !isDismissing,
            animated: entranceCompleted
        )
        updatePositionLabelAlpha(animated: entranceCompleted)

        if dismissRequest != lastDismissRequest {
            lastDismissRequest = dismissRequest
            beginProgrammaticDismissal()
        }
    }

    func prepareForRemoval() {
        loadingEntranceTask?.cancel()
        loadingEntranceTask = nil
        if imagePipeline !== PhotoImagePipeline.shared { imagePipeline.cancel() }
        dismissalTransition?.stop()
        dismissalTransition = nil
        currentAnimator?.stopAnimation(true)
        currentAnimator = nil
        loadTasks.values.forEach { $0.cancel() }
        loadTasks.removeAll()
        scrubber.prepareForRemoval()
    }

    private func updatePagingParallax() {
        let enabled = entranceCompleted && !reduceMotion && !isDismissing
            && interactiveDismissalPage == nil && !scrubberIsDriving
        for page in pages.values {
            let viewport = CGRect(
                x: pagingScrollView.contentOffset.x - page.frame.minX,
                y: 0, width: bounds.width, height: bounds.height
            )
            page.setPagingParallax(viewport: viewport, enabled: enabled)
        }
    }

    private var pageStride: CGFloat { bounds.width + interpageSpacing }

    private var currentPage: PhotoViewerPageView? {
        pages[selectedIndex]
    }

    private var currentPageIsZoomed: Bool {
        currentPage?.zoomView.isUserZoomedIn ?? false
    }

    private var dismissalFocusIndex: Int? {
        guard !images.isEmpty, pageStride > 0 else { return nil }
        let pagePosition = pagingScrollView.contentOffset.x / pageStride
        let lowerIndex = floor(pagePosition)
        let pageFraction = pagePosition - lowerIndex
        let proposedIndex: Int
        if abs(pageFraction - 0.5) <= 0.0001 {
            proposedIndex = selectedIndex
        } else {
            proposedIndex = Int(pageFraction > 0.5 ? lowerIndex + 1 : lowerIndex)
        }
        return min(max(proposedIndex, 0), images.count - 1)
    }

    private func rebuildPages(images: [URL], selection: Int) {
        loadingEntranceTask?.cancel()
        loadingEntranceTask = nil
        loadTasks.values.forEach { $0.cancel() }
        loadTasks.removeAll()
        pages.values.forEach { $0.removeFromSuperview() }
        pages.removeAll()
        self.images = images
        selectedIndex = min(max(selection, 0), max(images.count - 1, 0))
        updatePositionLabelSelection()
        entranceStarted = false
        entranceCompleted = false

        for index in images.indices {
            let page = PhotoViewerPageView()
            page.onRetry = { [weak self] in
                self?.pages[index]?.isLoadFailed = false
                self?.loadImage(at: index)
                self?.scrubber.retryThumbnail(at: index)
            }
            page.zoomView.onZoomChange = { [weak self, weak page] zoomed in
                guard let self, self.pages[self.selectedIndex] === page else { return }
                self.pagingScrollView.isScrollEnabled = !zoomed
                self.updatePagingParallax()
                self.scrubber.setChromeVisible(self.chromeVisible && !zoomed && !self.isDismissing, animated: true)
                self.updatePositionLabelAlpha(animated: true)
            }
            page.zoomView.onSingleTap = { [weak self] in self?.onSingleTap?() }
            page.accessibilityElementsHidden = index != selectedIndex
            pagingScrollView.addSubview(page)
            pages[index] = page
        }

        scrubber.imagePipeline = imagePipeline
        scrubber.setImages(images, selectedIndex: selectedIndex)
        updateMetadata()
        setNeedsLayout()
        layoutIfNeeded()
        loadImages(around: selectedIndex)
    }

    private func loadImages(around index: Int) {
        guard !images.isEmpty else { return }
        for candidate in max(0, index - 1)...min(images.count - 1, index + 1) {
            loadImage(at: candidate)
        }
    }

    private func loadImage(at index: Int) {
        guard images.indices.contains(index),
              let page = pages[index],
              page.image == nil,
              !page.isLoadFailed,
              loadTasks[index] == nil
        else { return }

        let url = images[index]
        if let cached = imagePipeline.cachedImage(for: url) {
            page.setImage(cached)
            startEntranceIfPossible()
            onImageLoaded?()
            return
        }
        page.setLoading()
        let pipeline = imagePipeline
        loadTasks[index] = Task { [weak self, weak page] in
            let image: UIImage
            do {
                image = try await pipeline.image(for: url)
                try Task.checkCancellation()
            } catch {
                guard !Task.isCancelled, let self, let page, self.pages[index] === page else { return }
                self.loadTasks[index] = nil
                page.setFailed()
                if index == self.selectedIndex { self.showLoadingPresentation() }
                self.onLoadFailure?(url, error)
                return
            }
            guard !Task.isCancelled, let self, let page, self.pages[index] === page else { return }
            self.loadTasks[index] = nil
            page.setImage(image)
            self.startEntranceIfPossible()
            self.onImageLoaded?()
        }
    }

    private func startEntranceIfPossible() {
        guard !entranceStarted,
              window != nil,
              bounds.width > 1,
              bounds.height > 1
        else { return }

        guard let page = currentPage, let image = page.image else {
            // Present the backdrop and loading state immediately. Allow a short
            // grace period for a source-image transition before showing controls.
            backdropView.alpha = 1
            if images.isEmpty || currentPage?.isLoadFailed == true {
                showLoadingPresentation()
            } else if loadingEntranceTask == nil {
                loadingEntranceTask = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                    self?.showLoadingPresentation()
                }
            }
            return
        }

        loadingEntranceTask?.cancel()
        loadingEntranceTask = nil
        entranceStarted = true
        layoutIfNeeded()
        let destination = aspectFitRect(for: image.size, in: bounds)
        let start = convertedSourceFrame() ?? destination
        let snapshot = UIImageView(image: image)
        snapshot.contentMode = .scaleAspectFit
        snapshot.clipsToBounds = true
        snapshot.frame = start
        snapshot.layer.cornerCurve = .continuous
        snapshot.layer.cornerRadius = sourceFrame == nil ? 0 : 8
        insertSubview(snapshot, aboveSubview: pagingScrollView)
        transitionImageView = snapshot
        page.alpha = 0

        if reduceMotion {
            snapshot.frame = destination
            backdropView.alpha = 1
            completeEntrance(page: page, snapshot: snapshot)
            return
        }

        let animator = UIViewPropertyAnimator(duration: 0.30, dampingRatio: 1) {
            self.backdropView.alpha = 1
            snapshot.frame = destination
            snapshot.layer.cornerRadius = 0
        }
        currentAnimator = animator
        animator.addCompletion { [weak self, weak page, weak snapshot] _ in
            guard let self, let page, let snapshot else { return }
            self.completeEntrance(page: page, snapshot: snapshot)
        }
        animator.startAnimation()
    }

    private func completeEntrance(page: PhotoViewerPageView, snapshot: UIImageView) {
        page.alpha = 1
        snapshot.removeFromSuperview()
        transitionImageView = nil
        currentAnimator = nil
        entranceCompleted = true
        scrubber.setChromeVisible(chromeVisible && !currentPageIsZoomed, animated: !reduceMotion)
        updatePositionLabelAlpha(animated: !reduceMotion)
        onEntranceCompleted?()
    }

    private func showLoadingPresentation() {
        guard !entranceStarted, !isDismissing else { return }
        loadingEntranceTask?.cancel()
        loadingEntranceTask = nil
        entranceStarted = true
        entranceCompleted = true
        backdropView.alpha = 1
        scrubber.setChromeVisible(chromeVisible && !currentPageIsZoomed, animated: !reduceMotion)
        onEntranceCompleted?()
        updatePositionLabelAlpha(animated: !reduceMotion)
    }

    private func updatePositionLabelAlpha(animated: Bool) {
        let isVisible = entranceCompleted
            && chromeVisible
            && positionLabelEnabled && images.count > 1
            && !currentPageIsZoomed
        let progress = min(max(positionLabelDismissalProgress, 0), 1)
        let footerAlpha = accessoryDismissalAlpha(progress: positionLabelDismissalProgress)
        let targetAlpha: CGFloat = isVisible ? footerAlpha : 0
        let captionAlpha: CGFloat = hasCaption && chromeVisible && entranceCompleted && !currentPageIsZoomed ? footerAlpha : 0
        positionLabel.accessibilityElementsHidden = targetAlpha <= 0.01
        captionLabel.accessibilityElementsHidden = captionAlpha <= 0.01
        let changes = {
            self.positionLabel.alpha = targetAlpha
            self.captionLabel.alpha = captionAlpha
        }
        customChromeContainer.alpha = chromeVisible && entranceCompleted ? 1 - progress : 0
        customChromeContainer.accessibilityElementsHidden = customChromeContainer.alpha <= 0.01
        if animated {
            UIView.animate(withDuration: 0.16, animations: changes)
        } else {
            changes()
        }
    }

    private func convertedSourceFrame() -> CGRect? {
        guard let sourceFrame, let window else { return nil }
        let windowRect = window.convert(sourceFrame, from: nil)
        let localRect = convert(windowRect, from: window)
        guard localRect.width > 1, localRect.height > 1,
              localRect.intersects(bounds.insetBy(dx: -bounds.width, dy: -bounds.height))
        else { return nil }
        return localRect
    }

    private func aspectFitRect(for imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: bounds.midX - size.width / 2,
            y: bounds.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    private func selectFromScrubber(_ index: Int) {
        guard index != selectedIndex else { return }
        scrubberIsDriving = true
        let previous = selectedIndex
        selectedIndex = index
        updateMetadata()
        updatePositionLabelSelection()
        updatePageAccessibility()
        pages[previous]?.zoomView.resetZoom(animated: false)
        pagingScrollView.isScrollEnabled = true
        loadImages(around: index)
        pagingScrollView.contentOffset = CGPoint(x: CGFloat(index) * pageStride, y: 0)
        scrubberIsDriving = false
        updatePagingParallax()
        onSelectionChanged?(index)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView else { return }
        let progress = max(
            0,
            min(CGFloat(max(images.count - 1, 0)), scrollView.contentOffset.x / pageStride)
        )
        pendingPageIndex = nil
        scrubber.beginPagerMovement(at: progress)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView, !isLayingOut else { return }
        updatePagingParallax()
        guard !scrubberIsDriving,
              scrollView.isDragging || pendingPageIndex != nil,
              pageStride > 0
        else { return }
        let progress = max(0, min(CGFloat(max(images.count - 1, 0)), scrollView.contentOffset.x / pageStride))
        scrubber.updatePagerProgress(progress)
        if !scrollView.isDragging,
           let pendingPageIndex,
           abs(scrollView.contentOffset.x - CGFloat(pendingPageIndex) * pageStride) <= 0.5 {
            finishPagerMovement(at: pendingPageIndex)
        }
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        guard scrollView === pagingScrollView, pageStride > 0 else { return }
        // Preserve UIKit's velocity-sensitive paging target, including short
        // flicks that would not cross half a page under ordinary deceleration.
        let target = min(
            max(Int((targetContentOffset.pointee.x / pageStride).rounded()), 0),
            max(images.count - 1, 0)
        )
        pendingPageIndex = target
        targetContentOffset.pointee.x = CGFloat(target) * pageStride
        let direction = velocity.x == 0 ? 0 : (velocity.x > 0 ? 1 : -1)
        loadImage(at: target + direction)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        guard scrollView === pagingScrollView, !decelerate else { return }
        let target = pendingPageIndex ?? Int((scrollView.contentOffset.x / pageStride).rounded())
        let targetOffset = CGPoint(x: CGFloat(target) * pageStride, y: 0)
        guard abs(scrollView.contentOffset.x - targetOffset.x) > 0.5 else {
            finishPagerMovement(at: target)
            return
        }
        if reduceMotion {
            scrollView.contentOffset = targetOffset
            finishPagerMovement(at: target)
        } else {
            scrollView.setContentOffset(targetOffset, animated: true)
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView else { return }
        finishPagerMovement(at: pendingPageIndex)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView else { return }
        finishPagerMovement()
    }

    private func finishPagerMovement(at targetIndex: Int? = nil) {
        guard pageStride > 0 else { return }
        let index = min(
            max(targetIndex ?? Int((pagingScrollView.contentOffset.x / pageStride).rounded()), 0),
            max(images.count - 1, 0)
        )
        pendingPageIndex = nil
        commitVisiblePage(index)
        scrubber.endPagerMovement(selectedIndex: index)
        pagingScrollView.contentOffset.x = CGFloat(index) * pageStride
        updatePagingParallax()
    }

    private func commitVisiblePage(_ index: Int) {
        guard images.indices.contains(index) else { return }
        guard index != selectedIndex else { return }
        let previous = selectedIndex
        selectedIndex = index
        updateMetadata()
        updatePositionLabelSelection()
        updatePageAccessibility()
        pages[previous]?.zoomView.resetZoom(animated: false)
        loadImages(around: index)
        onSelectionChanged?(index)
    }

    private func updatePositionLabelSelection() {
        guard !images.isEmpty else { return }
        let position = "Photo \(selectedIndex + 1) of \(images.count)"
        setPositionLabel(
            text: "\(selectedIndex + 1) of \(images.count)",
            accessibilityLabel: position,
            visible: positionLabelEnabled
        )
    }

    private func updatePageAccessibility() {
        for (index, page) in pages {
            page.accessibilityElementsHidden = index != selectedIndex
        }
    }

    private func isolateDismissalPage(_ focusedPage: PhotoViewerPageView?) {
        for page in pages.values {
            page.isHidden = focusedPage != nil && page !== focusedPage
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === edgeDismissalPan {
            // UIScreenEdgePanGestureRecognizer owns edge and direction intent.
            // It can ask permission before reporting nonzero pan velocity.
            return !isDismissing && !edgeDismissalActive && currentAnimator == nil
        }
        guard !edgeDismissalActive, entranceCompleted,
              !isDismissing,
              let candidateIndex = dismissalFocusIndex,
              let candidatePage = pages[candidateIndex],
              candidatePage.image != nil
        else { return false }

        if gestureRecognizer === dismissalPan {
            let velocity = dismissalPan.velocity(in: self)
            let translation = dismissalPan.translation(in: self)
            let intent = hypot(velocity.x, velocity.y) > 1 ? velocity : translation
            return abs(intent.y) > abs(intent.x) * verticalSwipeBias
                && candidatePage.zoomView.canYieldVerticalPanToDismissal(fingerTranslationY: intent.y)
        }

        if gestureRecognizer === dismissalPinch {
            guard dismissalPinch.velocity < 0,
                  !candidatePage.zoomView.isUserZoomedIn
            else { return false }
            let touchCenter = dismissalPinch.location(in: self)
            return candidatePage.zoomView.displayedImageFrame(in: self).contains(touchCenter)
        }

        return false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        if gestureRecognizer === edgeDismissalPan {
            return otherGestureRecognizer === pagingScrollView.panGestureRecognizer
                || pages.values.contains { otherGestureRecognizer === $0.zoomView.panGestureRecognizer }
        }
        if gestureRecognizer === dismissalPan {
            if otherGestureRecognizer === pagingScrollView.panGestureRecognizer {
                return true
            }
            return pages.values.contains {
                otherGestureRecognizer === $0.zoomView.panGestureRecognizer
            }
        }
        if gestureRecognizer === dismissalPinch {
            return pages.values.contains {
                otherGestureRecognizer === $0.zoomView.pinchGestureRecognizer
            }
        }
        return false
    }

    @objc private func handleEdgeDismissal(_ recognizer: UIScreenEdgePanGestureRecognizer) {
        let direction: CGFloat = recognizer.edges == .right ? -1 : 1
        updateEdgeDismissal(
            state: recognizer.state,
            translation: recognizer.translation(in: self).x * direction,
            velocity: recognizer.velocity(in: self).x * direction,
            direction: direction
        )
    }

    // The edge gesture owns the presentation rather than an image snapshot, so
    // it remains available before an image loads and after a request fails.
    func updateEdgeDismissal(
        state: UIGestureRecognizer.State, translation: CGFloat, velocity: CGFloat, direction: CGFloat = 1
    ) {
        switch state {
        case .began:
            guard !isDismissing, !edgeDismissalActive, currentAnimator == nil else { return }
            showLoadingPresentation()
            edgeDismissalActive = true
            pagingScrollView.isScrollEnabled = false
            onDismissalInteractionChanged?(true)
            applyEdgeDismissal(translation: translation, direction: direction)
        case .changed:
            guard edgeDismissalActive else { return }
            applyEdgeDismissal(translation: translation, direction: direction)
        case .ended, .cancelled, .failed:
            guard edgeDismissalActive else { return }
            let finish = state == .ended && velocity >= 0
                && (translation > bounds.width * 0.22 || (translation > 10 && velocity > 600))
            finishEdgeDismissal(completed: finish, direction: direction)
        default:
            break
        }
    }

    private func applyEdgeDismissal(translation: CGFloat, direction: CGFloat) {
        let progress = min(max(translation / max(bounds.width, 1), 0), 1)
        transform = reduceMotion ? .identity : CGAffineTransform(translationX: max(0, translation) * direction, y: 0)
        alpha = 1 - progress
        chromeBridge?.setDismissal(active: true, progress: progress)
    }

    private func finishEdgeDismissal(completed: Bool, direction: CGFloat) {
        isDismissing = completed
        let animator = UIViewPropertyAnimator(duration: reduceMotion ? 0.12 : 0.22, dampingRatio: 1) {
            self.transform = completed && !self.reduceMotion
                ? CGAffineTransform(translationX: self.bounds.width * direction, y: 0) : .identity
            self.alpha = completed ? 0 : 1
            self.chromeBridge?.setDismissal(active: true, progress: completed ? 1 : 0)
        }
        currentAnimator = animator
        animator.addCompletion { [weak self] _ in
            guard let self else { return }
            self.currentAnimator = nil
            self.edgeDismissalActive = false
            if completed {
                self.onDismissed?()
            } else {
                self.pagingScrollView.isScrollEnabled = !self.currentPageIsZoomed
                self.chromeBridge?.setDismissal(active: false, progress: 0)
                self.onDismissalInteractionChanged?(false)
            }
        }
        animator.startAnimation()
    }

    @objc private func handleDismissalPan(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)

        switch recognizer.state {
        case .began:
            guard let page = preparePageForInteractiveDismissal() else { return }
            currentAnimator?.stopAnimation(true)
            currentAnimator = nil
            guard beginPersistentDismissalTransition(
                from: page,
                touchLocation: recognizer.location(in: self)
            ) else {
                restorePagingAfterDismissal(settlingIndex: interactiveDismissalSettlingIndex)
                return
            }
            onDismissalInteractionChanged?(true)
            chromeBridge?.setDismissal(active: true, progress: 0)
            scrubber.setDismissalProgress(0)
            positionLabelDismissalProgress = 0
            updatePositionLabelAlpha(animated: false)
            beginDismissalDirectionTracking(at: translation.y)
            applyDismissalTransform(translation: translation)
        case .changed:
            guard interactiveDismissalPage != nil else { return }
            updateDismissalDirectionTracking(at: translation.y)
            applyDismissalTransform(translation: translation)
        case .ended:
            guard let page = interactiveDismissalPage else { return }
            updateDismissalDirectionTracking(at: translation.y)
            finishInteractiveDismissal(
                page: page,
                cancelled: false,
                translation: translation,
                velocity: recognizer.velocity(in: self)
            )
        case .cancelled, .failed:
            guard let page = interactiveDismissalPage else { return }
            finishInteractiveDismissal(
                page: page,
                cancelled: true,
                translation: translation,
                velocity: recognizer.velocity(in: self)
            )
        default:
            break
        }
    }

    @objc private func handleDismissalPinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard let page = preparePageForInteractiveDismissal() else { return }
            currentAnimator?.stopAnimation(true)
            currentAnimator = nil
            let touchCenter = recognizer.location(in: self)
            guard beginPersistentDismissalTransition(
                from: page,
                touchLocation: touchCenter
            ) else {
                restorePagingAfterDismissal(settlingIndex: interactiveDismissalSettlingIndex)
                return
            }
            initialPinchCentroid = touchCenter
            beginPinchDirectionTracking(scale: recognizer.scale, velocity: recognizer.velocity)
            onDismissalInteractionChanged?(true)
            chromeBridge?.setDismissal(active: true, progress: 0)
            scrubber.setDismissalProgress(0)
            positionLabelDismissalProgress = 0
            updatePositionLabelAlpha(animated: false)
            applyPinchDismissalTransform(recognizer)
        case .changed:
            guard interactiveDismissalPage != nil else { return }
            updatePinchDirectionTracking(scale: recognizer.scale)
            applyPinchDismissalTransform(recognizer)
        case .ended:
            guard let page = interactiveDismissalPage else { return }
            updatePinchDirectionTracking(scale: recognizer.scale)
            finishPinchDismissal(page: page, cancelled: false)
        case .cancelled, .failed:
            guard let page = interactiveDismissalPage else { return }
            finishPinchDismissal(page: page, cancelled: true)
        default:
            break
        }
    }

    private func applyPinchDismissalTransform(_ recognizer: UIPinchGestureRecognizer) {
        guard let transition = dismissalTransition else { return }
        let snapshot = transition.snapshot
        let scale = min(max(recognizer.scale, 0.2), 1.25)
        let touchCenter = recognizer.location(in: self)
        let translation = CGPoint(
            x: touchCenter.x - initialPinchCentroid.x,
            y: touchCenter.y - initialPinchCentroid.y
        )
        let localCenter = CGPoint(
            x: transition.initialBounds.midX,
            y: transition.initialBounds.midY
        )
        let pivotShift = CGPoint(
            x: (1 - scale) * (initialDismissTouch.x - localCenter.x),
            y: (1 - scale) * (initialDismissTouch.y - localCenter.y)
        )
        snapshot.transform = CGAffineTransform(scaleX: scale, y: scale)
        snapshot.center = CGPoint(
            x: transition.initialCenter.x + translation.x + pivotShift.x,
            y: transition.initialCenter.y + translation.y + pivotShift.y
        )

        let progress = min(max((1 - scale) * 1.5, 0), 1)
        transition.update(interactionProgress: progress)
        backdropView.alpha = 1 - progress * 0.82
        chromeBridge?.setDismissal(active: true, progress: progress)
        scrubber.setDismissalProgress(progress)
        positionLabelDismissalProgress = progress
        updatePositionLabelAlpha(animated: false)
    }

    private func beginPinchDirectionTracking(scale: CGFloat, velocity: CGFloat) {
        pinchDirectionIsInward = velocity < 0
        pinchDirectionExtremeScale = scale
    }

    private func updatePinchDirectionTracking(scale: CGFloat) {
        let minimumDirectionChange: CGFloat = 0.05
        if pinchDirectionIsInward {
            pinchDirectionExtremeScale = min(pinchDirectionExtremeScale, scale)
            if scale - pinchDirectionExtremeScale > minimumDirectionChange {
                pinchDirectionIsInward = false
                pinchDirectionExtremeScale = scale
            }
        } else {
            pinchDirectionExtremeScale = max(pinchDirectionExtremeScale, scale)
            if pinchDirectionExtremeScale - scale > minimumDirectionChange {
                pinchDirectionIsInward = true
                pinchDirectionExtremeScale = scale
            }
        }
    }

    private func finishPinchDismissal(
        page: PhotoViewerPageView,
        cancelled: Bool
    ) {
        if !cancelled && pinchDirectionIsInward {
            resumePersistentDismissal(from: page)
        } else {
            cancelPersistentDismissal(page: page, initialVelocity: .zero)
        }
    }

    private func preparePageForInteractiveDismissal() -> PhotoViewerPageView? {
        guard let index = dismissalFocusIndex,
              let page = pages[index]
        else { return nil }

        // Set this before publishing the selection change below so any layout
        // pass triggered by SwiftUI cannot recenter the scroll view.
        interactiveDismissalPage = page
        isolateDismissalPage(page)
        // Center the most visible photo before dismissal and hide its neighbors.
        let focusedOffset = CGPoint(x: CGFloat(index) * pageStride, y: 0)
        pagingScrollView.setContentOffset(focusedOffset, animated: false)
        commitVisiblePage(index)
        scrubber.endPagerMovement(selectedIndex: index)
        interactiveDismissalSettlingIndex = index
        interactiveDismissalTargetOffset = focusedOffset
        pendingPageIndex = nil
        return page
    }

    private func beginPersistentDismissalTransition(
        from page: PhotoViewerPageView,
        touchLocation: CGPoint
    ) -> Bool {
        guard let image = page.image else { return false }
        page.setPagingParallax(viewport: .zero, enabled: false)
        let startFrame = page.zoomView.displayedImageFrame(in: self)
        guard startFrame.width > 0, startFrame.height > 0 else { return false }

        let snapshot = UIImageView(image: image)
        snapshot.contentMode = .scaleAspectFit
        snapshot.clipsToBounds = true
        snapshot.frame = startFrame
        snapshot.layer.cornerCurve = .continuous
        insertSubview(snapshot, aboveSubview: pagingScrollView)

        let transition = PhotoViewerDismissalTransition(
            snapshot: snapshot,
            reduceMotion: reduceMotion
        )
        dismissalTransition = transition
        transitionImageView = snapshot
        currentAnimator = nil
        initialDismissTouch = CGPoint(
            x: touchLocation.x - startFrame.minX,
            y: touchLocation.y - startFrame.minY
        )
        page.alpha = 0
        return true
    }

    private func applyDismissalTransform(translation: CGPoint) {
        guard let transition = dismissalTransition else { return }
        let snapshot = transition.snapshot
        let horizontal = resisted(translation.x, distance: 100)
        let vertical = translation.y >= 0 ? translation.y : resisted(translation.y, distance: 100)
        let downwardDistance = max(vertical, 0)
        let cosineScale = cos(atan(downwardDistance / 200))
        let scale = 1 + (cosineScale - 1) * 0.5
        let center = CGPoint(
            x: transition.initialBounds.midX,
            y: transition.initialBounds.midY
        )
        let pivotShift = CGPoint(
            x: (1 - scale) * (initialDismissTouch.x - center.x),
            y: (1 - scale) * (initialDismissTouch.y - center.y)
        )
        snapshot.transform = CGAffineTransform(scaleX: scale, y: scale)
        snapshot.center = CGPoint(
            x: transition.initialCenter.x + horizontal + pivotShift.x,
            y: transition.initialCenter.y + vertical + pivotShift.y
        )
        let progress = downwardDistance / 400
        transition.update(interactionProgress: progress)
        backdropView.alpha = 1 - min(progress, 1) * 0.82
        chromeBridge?.setDismissal(active: true, progress: progress)
        scrubber.setDismissalProgress(progress)
        positionLabelDismissalProgress = progress
        updatePositionLabelAlpha(animated: false)
    }

    private func resisted(_ value: CGFloat, distance: CGFloat) -> CGFloat {
        guard value != 0 else { return 0 }
        return value.sign == .minus
            ? -distance * log(1 + abs(value) / distance)
            : distance * log(1 + abs(value) / distance)
    }

    private func beginDismissalDirectionTracking(at translationY: CGFloat) {
        dismissalDirectionIsDown = translationY > 0
        dismissalDirectionExtremeY = translationY
    }

    private func updateDismissalDirectionTracking(at translationY: CGFloat) {
        let minimumDirectionChange: CGFloat = 5
        if dismissalDirectionIsDown {
            dismissalDirectionExtremeY = max(dismissalDirectionExtremeY, translationY)
            if dismissalDirectionExtremeY - translationY > minimumDirectionChange {
                dismissalDirectionIsDown = false
                dismissalDirectionExtremeY = translationY
            }
        } else {
            dismissalDirectionExtremeY = min(dismissalDirectionExtremeY, translationY)
            if translationY - dismissalDirectionExtremeY > minimumDirectionChange {
                dismissalDirectionIsDown = true
                dismissalDirectionExtremeY = translationY
            }
        }
    }

    private func finishInteractiveDismissal(
        page: PhotoViewerPageView,
        cancelled: Bool,
        translation: CGPoint,
        velocity: CGPoint
    ) {
        // Upward movement rubber-bands back. A downward release can dismiss.
        let shouldFinish = !cancelled && dismissalDirectionIsDown
        if shouldFinish {
            resumePersistentDismissal(from: page)
        } else {
            let initialVelocity = dismissalTransition.map {
                cancellationSpringVelocity(
                    translation: translation,
                    velocity: velocity,
                    transition: $0
                )
            } ?? .zero
            cancelPersistentDismissal(page: page, initialVelocity: initialVelocity)
        }
    }

    private func cancelPersistentDismissal(
        page: PhotoViewerPageView,
        initialVelocity: CGVector
    ) {
        let targetOffset = interactiveDismissalTargetOffset
        let settlingIndex = interactiveDismissalSettlingIndex
        guard let transition = dismissalTransition else {
            page.alpha = 1
            restorePagingAfterDismissal(settlingIndex: settlingIndex)
            return
        }
        currentAnimator = transition.resume(
            bounds: transition.initialBounds,
            center: transition.initialCenter,
            cornerRadius: 0,
            alpha: 1,
            initialVelocity: initialVelocity,
            alongside: {
                if let targetOffset {
                    self.pagingScrollView.contentOffset = targetOffset
                }
                self.backdropView.alpha = 1
                self.chromeBridge?.setDismissal(active: true, progress: 0)
                self.scrubber.setDismissalProgress(0)
                self.positionLabelDismissalProgress = 0
                self.updatePositionLabelAlpha(animated: false)
            }, completion: { [weak self, weak page] in
            guard let self else { return }
            page?.alpha = 1
            transition.snapshot.removeFromSuperview()
            self.dismissalTransition = nil
            self.transitionImageView = nil
            self.currentAnimator = nil
            self.restorePagingAfterDismissal(settlingIndex: settlingIndex)
            self.scrubber.setChromeVisible(self.chromeVisible && !self.currentPageIsZoomed, animated: true)
            self.chromeBridge?.setDismissal(active: false, progress: 0)
            self.onDismissalInteractionChanged?(false)
        })
    }

    private func cancellationSpringVelocity(
        translation: CGPoint,
        velocity: CGPoint,
        transition: PhotoViewerDismissalTransition
    ) -> CGVector {
        // Apply the resistance derivative to the release velocity so the
        // return spring starts at the image's current on-screen velocity.
        let horizontalDerivative = 1 / (1 + abs(translation.x) / 100)
        let verticalDerivative = translation.y >= 0
            ? 1
            : 1 / (1 + abs(translation.y) / 100)
        let trackedVelocity = CGPoint(
            x: velocity.x * horizontalDerivative,
            y: velocity.y * verticalDerivative
        )
        return CGVector(
            dx: normalizedSpringVelocity(
                trackedVelocity.x,
                remainingDistance: transition.initialCenter.x - transition.snapshot.center.x
            ),
            dy: normalizedSpringVelocity(
                trackedVelocity.y,
                remainingDistance: transition.initialCenter.y - transition.snapshot.center.y
            )
        )
    }

    private func normalizedSpringVelocity(
        _ velocity: CGFloat,
        remainingDistance: CGFloat
    ) -> CGFloat {
        guard abs(remainingDistance) > 0.5 else { return 0 }
        return velocity / remainingDistance
    }

    private func restorePagingAfterDismissal(settlingIndex: Int?) {
        interactiveDismissalPage = nil
        interactiveDismissalTargetOffset = nil
        interactiveDismissalSettlingIndex = nil
        dismissalDirectionIsDown = false
        dismissalDirectionExtremeY = 0
        initialPinchCentroid = .zero
        pinchDirectionIsInward = false
        pinchDirectionExtremeScale = 1
        isolateDismissalPage(nil)
        pagingScrollView.panGestureRecognizer.isEnabled = true
        if let settlingIndex {
            finishPagerMovement(at: settlingIndex)
        }
    }

    private func beginProgrammaticDismissal() {
        guard !isDismissing else { return }
        guard entranceCompleted, let page = currentPage, page.image != nil else {
            isDismissing = true
            loadingEntranceTask?.cancel()
            currentAnimator?.stopAnimation(true)
            currentAnimator = nil
            let finish = { [weak self] in self?.onDismissed?() }
            UIView.animate(withDuration: reduceMotion ? 0 : 0.15, animations: {
                self.alpha = 0
                self.chromeBridge?.setDismissal(active: true, progress: 1)
            }, completion: { _ in finish() })
            return
        }
        isolateDismissalPage(page)
        interactiveDismissalPage = page
        interactiveDismissalSettlingIndex = selectedIndex
        guard beginPersistentDismissalTransition(
            from: page,
            touchLocation: CGPoint(x: bounds.midX, y: bounds.midY)
        ) else {
            onDismissed?()
            return
        }
        onDismissalInteractionChanged?(true)
        chromeBridge?.setDismissal(active: true, progress: 0)
        scrubber.setDismissalProgress(0)
        positionLabelDismissalProgress = 0
        updatePositionLabelAlpha(animated: false)
        resumePersistentDismissal(from: page)
    }

    private func resumePersistentDismissal(from page: PhotoViewerPageView) {
        guard !isDismissing, let transition = dismissalTransition else {
            pagingScrollView.panGestureRecognizer.isEnabled = true
            onDismissed?()
            return
        }
        interactiveDismissalPage = nil
        interactiveDismissalTargetOffset = nil
        interactiveDismissalSettlingIndex = nil
        isDismissing = true
        let initialFrame = CGRect(
            x: transition.initialCenter.x - transition.initialBounds.width / 2,
            y: transition.initialCenter.y - transition.initialBounds.height / 2,
            width: transition.initialBounds.width,
            height: transition.initialBounds.height
        )
        let targetFrame = convertedSourceFrame()
            ?? initialFrame.offsetBy(dx: 0, dy: bounds.height * 0.25)
        currentAnimator = transition.resume(
            bounds: CGRect(origin: .zero, size: targetFrame.size),
            center: CGPoint(x: targetFrame.midX, y: targetFrame.midY),
            cornerRadius: sourceFrame == nil ? 0 : 8,
            alpha: 0,
            alongside: {
                self.backdropView.alpha = 0
                self.chromeBridge?.setDismissal(active: true, progress: 1)
                self.scrubber.setDismissalProgress(1)
                self.positionLabelDismissalProgress = 1
                self.updatePositionLabelAlpha(animated: false)
            }, completion: { [weak self] in
            guard let self else { return }
            transition.snapshot.removeFromSuperview()
            self.dismissalTransition = nil
            self.transitionImageView = nil
            self.currentAnimator = nil
            self.isDismissing = false
            self.pagingScrollView.panGestureRecognizer.isEnabled = true
            self.onDismissed?()
        })
    }
}

@MainActor
private final class PhotoViewerPageView: UIView {
    let zoomView = PhotoZoomScrollView()
    private let parallaxClipView = UIView()
    private let parallaxContentView = UIView()
    private var pagingViewport = CGRect.zero
    private var pagingParallaxEnabled = false
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let failureStack = UIStackView()
    var onRetry: (() -> Void)?
    var isLoadFailed = false
    private(set) var image: UIImage?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        parallaxClipView.clipsToBounds = true
        addSubview(parallaxClipView)
        parallaxClipView.addSubview(parallaxContentView)
        parallaxContentView.addSubview(zoomView)
        spinner.color = .white
        spinner.startAnimating()
        addSubview(spinner)
        let message = UILabel()
        message.text = "Couldn’t Load Photo"
        message.textColor = .white
        message.font = .preferredFont(forTextStyle: .body)
        message.adjustsFontForContentSizeCategory = true
        message.textAlignment = .center
        message.numberOfLines = 0
        let retry = UIButton(type: .system)
        retry.setTitle("Retry", for: .normal)
        retry.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        retry.titleLabel?.adjustsFontForContentSizeCategory = true
        retry.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        retry.addAction(UIAction { [weak self] _ in self?.onRetry?() }, for: .touchUpInside)
        failureStack.axis = .vertical
        failureStack.spacing = 12
        failureStack.addArrangedSubview(message)
        failureStack.addArrangedSubview(retry)
        failureStack.isHidden = true
        addSubview(failureStack)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutPhotoContent()
        let zoomFrame = parallaxContentView.bounds
        if zoomView.frame != zoomFrame {
            // Setting a nested scroll view's frame can synchronously notify the pager.
            zoomView.frame = zoomFrame
        }
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let failureSize = failureStack.systemLayoutSizeFitting(
            CGSize(width: max(1, bounds.width - 48), height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
        )
        failureStack.frame = CGRect(x: 24, y: bounds.midY - failureSize.height / 2,
                                    width: max(1, bounds.width - 48), height: failureSize.height)
    }

    func setPagingParallax(viewport: CGRect, enabled: Bool) {
        pagingViewport = viewport
        pagingParallaxEnabled = enabled
        layoutPhotoContent()
    }

    private func layoutPhotoContent() {
        var clipRect = bounds
        var offset: CGFloat = 0
        if pagingParallaxEnabled, !zoomView.isUserZoomedIn,
           let image, image.size.width > 0, image.size.height > 0 {
            let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let imageFrame = CGRect(
                x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                width: size.width, height: size.height
            )
            offset = PhotoPagingParallax.offset(
                for: imageFrame, in: pagingViewport,
                displayScale: window?.screen.scale ?? traitCollection.displayScale
            )
            if offset != 0 { clipRect = imageFrame }
        }
        // Keep the clipping window fixed while the full-size zoom canvas moves
        // inside it. At rest, during zoom, or with Reduce Motion, use the full
        // canvas so neither gestures nor the source-image handoff are cropped.
        parallaxClipView.frame = clipRect
        parallaxContentView.bounds = CGRect(origin: .zero, size: bounds.size)
        parallaxContentView.center = CGPoint(
            x: bounds.midX - clipRect.minX + offset,
            y: bounds.midY - clipRect.minY
        )
    }

    func setImage(_ image: UIImage) {
        isLoadFailed = false
        failureStack.isHidden = true
        self.image = image
        zoomView.setImage(image)
        layoutPhotoContent()
        spinner.stopAnimating()
    }

    func setLoading() {
        isLoadFailed = false
        failureStack.isHidden = true
        spinner.startAnimating()
    }

    func setFailed() {
        isLoadFailed = true
        spinner.stopAnimating()
        failureStack.isHidden = false
        setNeedsLayout()
    }
}

@MainActor
private final class PhotoViewerFilmstripView: UIView, UIScrollViewDelegate {
    var onSelectionChanged: ((Int) -> Void)?
    var imagePipeline = PhotoImagePipeline.shared

    private let scrollView = UIScrollView()
    private var buttons: [UIButton] = []
    private var images: [URL] = []
    private var thumbnailTasks: [Task<Void, Never>] = []
    private var itemFrames: [CGRect] = []
    private var selectedIndex = 0
    private var pagerProgress: CGFloat?
    private var isUpdatingOffset = false
    private var chromeVisible = true
    private var dismissalProgress: CGFloat = 0
    private var requestedAlpha: CGFloat?
    private var layoutAnimator: UIViewPropertyAnimator?
    private let feedback = UISelectionFeedbackGenerator()
    private let itemHeight: CGFloat = 32
    private let movingWidth: CGFloat = 20
    private let restingWidth: CGFloat = 30
    private let spacing: CGFloat = 5
    private let expandedPadding: CGFloat = 9

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        scrollView.delegate = self
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.decelerationRate = .fast
        scrollView.contentInsetAdjustmentBehavior = .never
        addSubview(scrollView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        scrollView.frame = bounds
        if let pagerProgress {
            layoutForPagerProgress(pagerProgress)
        } else {
            layoutItems(moving: isMoving, centerProgress: CGFloat(selectedIndex), animated: false)
        }
    }

    private var isMoving: Bool {
        scrollView.isDragging || scrollView.isDecelerating
    }

    func setImages(_ images: [URL], selectedIndex: Int) {
        prepareForRemoval()
        buttons.forEach { $0.removeFromSuperview() }
        buttons.removeAll()
        self.images = images
        self.selectedIndex = min(max(selectedIndex, 0), max(images.count - 1, 0))

        for index in images.indices {
            let button = UIButton(type: .custom)
            button.tag = index
            button.backgroundColor = UIColor.white.withAlphaComponent(0.12)
            button.clipsToBounds = true
            button.layer.cornerRadius = 3
            button.layer.cornerCurve = .continuous
            button.imageView?.contentMode = .scaleAspectFill
            button.accessibilityLabel = "Photo \(index + 1) of \(images.count)"
            button.addTarget(self, action: #selector(thumbnailTapped(_:)), for: .touchUpInside)
            scrollView.addSubview(button)
            buttons.append(button)
            loadThumbnail(at: index, url: images[index])
        }
        updateAccessibilitySelection()
        setNeedsLayout()
    }

    func prepareForRemoval() {
        layoutAnimator?.stopAnimation(true)
        layoutAnimator = nil
        thumbnailTasks.forEach { $0.cancel() }
        thumbnailTasks.removeAll()
    }

    func setChromeVisible(_ visible: Bool, animated: Bool) {
        chromeVisible = visible
        let targetAlpha = baseAlpha * dismissalAlpha
        guard requestedAlpha != targetAlpha else { return }
        requestedAlpha = targetAlpha
        let changes = { self.alpha = targetAlpha }
        if animated {
            UIView.animate(withDuration: 0.16, animations: changes)
        } else {
            changes()
        }
    }

    func setDismissalProgress(_ progress: CGFloat) {
        dismissalProgress = progress
        requestedAlpha = nil
        alpha = baseAlpha * dismissalAlpha
    }

    private var baseAlpha: CGFloat {
        chromeVisible && images.count > 1 ? 1 : 0
    }

    private var dismissalAlpha: CGFloat {
        accessoryDismissalAlpha(progress: dismissalProgress)
    }

    func setSelectedIndex(_ index: Int, animated: Bool) {
        guard images.indices.contains(index) else { return }
        selectedIndex = index
        updateAccessibilitySelection()
        layoutItems(moving: false, centerProgress: CGFloat(index), animated: animated)
    }

    func beginPagerMovement(at progress: CGFloat) {
        pagerProgress = progress
        layoutForPagerProgress(progress)
    }

    func updatePagerProgress(_ progress: CGFloat) {
        guard !scrollView.isDragging else { return }
        pagerProgress = progress
        layoutForPagerProgress(progress)
    }

    func endPagerMovement(selectedIndex: Int) {
        pagerProgress = nil
        self.selectedIndex = selectedIndex
        updateAccessibilitySelection()
        layoutItems(moving: false, centerProgress: CGFloat(selectedIndex), animated: false)
    }

    private func loadThumbnail(at index: Int, url: URL) {
        let pipeline = imagePipeline
        let task = Task { [weak self] in
            do {
                let image = try await pipeline.thumbnail(for: url)
                guard !Task.isCancelled, let self, self.buttons.indices.contains(index) else { return }
                self.buttons[index].setImage(image, for: .normal)
            } catch {
                guard !Task.isCancelled, let self, self.buttons.indices.contains(index) else { return }
                self.buttons[index].setImage(UIImage(systemName: "exclamationmark.triangle"), for: .normal)
                self.buttons[index].tintColor = .white
            }
        }
        thumbnailTasks.append(task)
    }

    func retryThumbnail(at index: Int) {
        guard images.indices.contains(index) else { return }
        loadThumbnail(at: index, url: images[index])
    }

    func setAccessibilityLabels(_ labels: [String?]) {
        for (index, button) in buttons.enumerated() {
            let position = "Photo \(index + 1) of \(images.count)"
            if labels.indices.contains(index), let label = labels[index], !label.isEmpty {
                button.accessibilityLabel = "\(label), \(position)"
            } else {
                button.accessibilityLabel = position
            }
        }
    }

    private func frames(moving: Bool, selectedIndex: Int? = nil) -> [CGRect] {
        guard !buttons.isEmpty else { return [] }
        let selectedIndex = selectedIndex ?? self.selectedIndex
        let widths = buttons.indices.map { index in
            moving || index != selectedIndex ? movingWidth : restingWidth
        }
        var result: [CGRect] = []
        var center = bounds.width / 2
        for index in buttons.indices {
            let width = widths[index]
            if index > 0 {
                let left = index - 1
                let extra = !moving && (left == selectedIndex || index == selectedIndex) ? expandedPadding : 0
                center += widths[left] / 2 + spacing + extra + width / 2
            }
            result.append(CGRect(x: center - width / 2, y: 0, width: width, height: itemHeight))
        }
        return result
    }

    private func layoutForPagerProgress(_ progress: CGFloat) {
        guard bounds.width > 1, !buttons.isEmpty else { return }
        let clamped = min(max(progress, 0), CGFloat(buttons.count - 1))
        stopLayoutAnimationAtCurrentState()
        applyLoupeLayout(progress: clamped)

        let focusedIndex = Int(clamped.rounded())
        guard focusedIndex != selectedIndex else { return }
        selectedIndex = focusedIndex
        updateAccessibilitySelection()
    }

    private func applyLoupeLayout(progress: CGFloat) {
        let lower = Int(floor(progress))
        let upper = min(lower + 1, buttons.count - 1)
        let fraction = progress - CGFloat(lower)
        var weights = Array(repeating: CGFloat.zero, count: buttons.count)
        weights[lower] = upper == lower ? 1 : 1 - fraction
        weights[upper] += upper == lower ? 0 : fraction

        let widths = weights.map { weight in
            movingWidth + (restingWidth - movingWidth) * weight
        }
        var frames: [CGRect] = []
        frames.reserveCapacity(buttons.count)
        var center = bounds.width / 2
        for index in buttons.indices {
            let width = widths[index]
            if index > 0 {
                let left = index - 1
                let gap = spacing + expandedPadding * (weights[left] + weights[index])
                center += widths[left] / 2 + gap + width / 2
            }
            frames.append(CGRect(x: center - width / 2, y: 0, width: width, height: itemHeight))
        }
        apply(frames: frames, centerProgress: progress)
    }

    private func layoutItems(
        moving: Bool,
        centerProgress: CGFloat,
        animated: Bool,
        duration: TimeInterval = 0.22
    ) {
        guard bounds.width > 1, !buttons.isEmpty else { return }
        stopLayoutAnimationAtCurrentState()
        let newFrames = frames(moving: moving)
        let changes = { self.apply(frames: newFrames, centerProgress: centerProgress) }
        if animated {
            let animator = UIViewPropertyAnimator(duration: duration, dampingRatio: 1, animations: changes)
            layoutAnimator = animator
            animator.addCompletion { [weak self, weak animator] _ in
                guard self?.layoutAnimator === animator else { return }
                self?.layoutAnimator = nil
            }
            animator.startAnimation()
        } else {
            changes()
        }
    }

    private func stopLayoutAnimationAtCurrentState() {
        guard let layoutAnimator else { return }
        let visibleFrames = buttons.map { button in
            button.layer.presentation()?.frame ?? button.frame
        }
        let visibleOffset = scrollView.layer.presentation()?.bounds.origin.x ?? scrollView.contentOffset.x
        layoutAnimator.stopAnimation(true)
        self.layoutAnimator = nil
        itemFrames = visibleFrames
        isUpdatingOffset = true
        for (index, button) in buttons.enumerated() {
            button.frame = visibleFrames[index]
        }
        scrollView.contentOffset = CGPoint(x: visibleOffset, y: 0)
        isUpdatingOffset = false
    }

    private func apply(frames: [CGRect], centerProgress: CGFloat) {
        itemFrames = frames
        let contentWidth = (frames.last?.midX ?? bounds.midX) + bounds.width / 2
        isUpdatingOffset = true
        for (index, button) in buttons.enumerated() {
            button.frame = frames[index]
        }
        scrollView.contentSize = CGSize(width: max(bounds.width, contentWidth), height: bounds.height)
        scrollView.contentOffset = CGPoint(x: offset(for: centerProgress, frames: frames), y: 0)
        isUpdatingOffset = false
    }

    private func offset(for progress: CGFloat, frames: [CGRect]) -> CGFloat {
        guard !frames.isEmpty else { return 0 }
        let clamped = min(max(progress, 0), CGFloat(frames.count - 1))
        let lower = Int(floor(clamped))
        let upper = min(lower + 1, frames.count - 1)
        let fraction = clamped - CGFloat(lower)
        let center = frames[lower].midX + (frames[upper].midX - frames[lower].midX) * fraction
        return max(0, min(center - bounds.width / 2, max(0, scrollView.contentSize.width - bounds.width)))
    }

    private func nearestIndex(proposedOffset: CGFloat? = nil) -> Int {
        let visibleCenter = (proposedOffset ?? scrollView.contentOffset.x) + bounds.width / 2
        return itemFrames.indices.min {
            abs(itemFrames[$0].midX - visibleCenter) < abs(itemFrames[$1].midX - visibleCenter)
        } ?? selectedIndex
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        pagerProgress = nil
        feedback.prepare()
        layoutItems(moving: true, centerProgress: CGFloat(selectedIndex), animated: false)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !isUpdatingOffset, scrollView.isDragging || scrollView.isDecelerating else { return }
        let index = nearestIndex()
        guard index != selectedIndex else { return }
        selectedIndex = index
        updateAccessibilitySelection()
        feedback.selectionChanged()
        feedback.prepare()
        onSelectionChanged?(index)
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView,
        withVelocity velocity: CGPoint,
        targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        let target = nearestIndex(proposedOffset: targetContentOffset.pointee.x)
        targetContentOffset.pointee.x = offset(for: CGFloat(target), frames: itemFrames)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settleAfterScrolling() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        settleAfterScrolling()
    }

    private func settleAfterScrolling() {
        let index = nearestIndex()
        selectedIndex = index
        onSelectionChanged?(index)
        updateAccessibilitySelection()
        layoutItems(moving: false, centerProgress: CGFloat(index), animated: true)
    }

    @objc private func thumbnailTapped(_ sender: UIButton) {
        guard images.indices.contains(sender.tag) else { return }
        selectedIndex = sender.tag
        feedback.selectionChanged()
        onSelectionChanged?(sender.tag)
        updateAccessibilitySelection()
        layoutItems(moving: false, centerProgress: CGFloat(sender.tag), animated: true)
    }

    private func updateAccessibilitySelection() {
        for (index, button) in buttons.enumerated() {
            button.accessibilityTraits = index == selectedIndex ? [.button, .selected] : .button
        }
    }
}

private struct ZoomablePhoto: UIViewRepresentable {
    let image: CGImage
    let active: Bool
    let interactionEnabled: Bool
    let onZoomChange: (Bool) -> Void
    let onSingleTap: () -> Void

    func makeUIView(context: Context) -> PhotoZoomScrollView {
        let view = PhotoZoomScrollView()
        view.setImage(UIImage(cgImage: image))
        view.setInteractionEnabled(interactionEnabled)
        view.onZoomChange = onZoomChange
        view.onSingleTap = onSingleTap
        return view
    }

    func updateUIView(_ view: PhotoZoomScrollView, context: Context) {
        if view.imageView.image?.cgImage !== image {
            view.setImage(UIImage(cgImage: image))
        }
        view.onZoomChange = onZoomChange
        view.onSingleTap = onSingleTap
        view.setInteractionEnabled(interactionEnabled)
        if !active && view.zoomScale != 1 { view.setZoomScale(1, animated: false) }
    }
}

private final class PhotoZoomScrollView: UIScrollView, UIScrollViewDelegate {
    private static let fullyZoomedOutTolerance: CGFloat = 0.00001
    let imageView = UIImageView()
    var onZoomChange: ((Bool) -> Void)?
    var onSingleTap: (() -> Void)?
    private var viewport = CGSize.zero
    private var reportedZoomed = false
    private var interactionEnabled = true
    private let verticalSwipeBias: CGFloat = 1 / tan(.pi / 6)

    init() {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 6
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        alwaysBounceHorizontal = true
        alwaysBounceVertical = true
        panGestureRecognizer.maximumNumberOfTouches = 1
        panGestureRecognizer.isEnabled = false
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(singleTapRecognized))
        singleTap.require(toFail: doubleTap)
        addGestureRecognizer(singleTap)
        isAccessibilityElement = true
        accessibilityLabel = "Photo"
        accessibilityHint = "Pinch outward or double-tap to zoom. Pinch inward to close when zoomed out. When zoomed in, drag beyond the image edges. Swipe to change photos when zoomed out."
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Zoom in", target: self, selector: #selector(zoomIn)),
            UIAccessibilityCustomAction(name: "Reset zoom", target: self, selector: #selector(resetZoomAccessibility))
        ]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var isUserZoomedIn: Bool {
        zoomScale > minimumZoomScale + Self.fullyZoomedOutTolerance
    }

    func canYieldVerticalPanToDismissal(fingerTranslationY: CGFloat) -> Bool {
        guard isUserZoomedIn else { return true }
        let edgeTolerance: CGFloat = 1
        let minimumY = -adjustedContentInset.top
        let maximumY = max(
            minimumY,
            contentSize.height - bounds.height + adjustedContentInset.bottom
        )
        if fingerTranslationY > 0 {
            return contentOffset.y <= minimumY + edgeTolerance
        }
        if fingerTranslationY < 0 {
            return contentOffset.y >= maximumY - edgeTolerance
        }
        return false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === pinchGestureRecognizer,
           !isUserZoomedIn,
           (pinchGestureRecognizer?.velocity ?? 0) < 0 {
            return false
        }

        if gestureRecognizer === panGestureRecognizer {
            // Keep unzoomed drags with the gallery even if UIKit re-enables this recognizer.
            guard interactionEnabled, isUserZoomedIn else { return false }
            let velocity = panGestureRecognizer.velocity(in: self)
            let translation = panGestureRecognizer.translation(in: self)
            let intent = hypot(velocity.x, velocity.y) > 1 ? velocity : translation
            if abs(intent.y) > abs(intent.x) * verticalSwipeBias,
               canYieldVerticalPanToDismissal(fingerTranslationY: intent.y) {
                return false
            }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    func setImage(_ image: UIImage) {
        guard imageView.image !== image else { return }
        imageView.image = image
        viewport = .zero
        setNeedsLayout()
    }

    func resetZoom(animated: Bool) {
        setZoomScale(1, animated: animated)
    }

    func displayedImageFrame(in view: UIView) -> CGRect {
        imageView.convert(imageView.bounds, to: view)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != viewport, bounds.width > 0, bounds.height > 0 {
            viewport = bounds.size
            setZoomScale(1, animated: false)
            let imageSize = imageView.image?.size ?? viewport
            let scale = min(viewport.width / max(imageSize.width, 1), viewport.height / max(imageSize.height, 1))
            imageView.frame = CGRect(origin: .zero, size: CGSize(width: imageSize.width * scale, height: imageSize.height * scale))
            contentSize = imageView.bounds.size
        }
        updatePanInsets()
        centerImage()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let zoomed = isUserZoomedIn
        panGestureRecognizer.isEnabled = interactionEnabled && zoomed
        updatePanInsets()
        if reportedZoomed != zoomed {
            reportedZoomed = zoomed
            onZoomChange?(zoomed)
        }
        centerImage()
    }

    func setInteractionEnabled(_ enabled: Bool) {
        guard interactionEnabled != enabled else { return }
        interactionEnabled = enabled
        pinchGestureRecognizer?.isEnabled = enabled
        gestureRecognizers?.forEach { recognizer in
            if recognizer !== panGestureRecognizer && recognizer !== pinchGestureRecognizer {
                recognizer.isEnabled = enabled
            }
        }
        if !enabled && zoomScale != 1 {
            setZoomScale(1, animated: false)
        }
        panGestureRecognizer.isEnabled = enabled && isUserZoomedIn
    }

    private func updatePanInsets() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let progress = min(max((zoomScale - 1) / 0.5, 0), 1)
        contentInset = UIEdgeInsets(
            top: bounds.height * 0.5 * progress,
            left: bounds.width * 0.5 * progress,
            bottom: bounds.height * 0.5 * progress,
            right: bounds.width * 0.5 * progress
        )
    }

    private func centerImage() {
        imageView.center = CGPoint(
            x: max(contentSize.width, bounds.width) / 2,
            y: max(contentSize.height, bounds.height) / 2
        )
        accessibilityValue = "\(Int(zoomScale * 100)) percent zoom"
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if isUserZoomedIn {
            setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(
                to: CGRect(
                    x: point.x - size.width / 2,
                    y: point.y - size.height / 2,
                    width: size.width,
                    height: size.height
                ),
                animated: true
            )
        }
    }

    @objc private func singleTapRecognized() {
        onSingleTap?()
    }

    @objc private func zoomIn() -> Bool {
        setZoomScale(2.5, animated: true)
        return true
    }

    @objc private func resetZoomAccessibility() -> Bool {
        resetZoom(animated: true)
        return true
    }
}
