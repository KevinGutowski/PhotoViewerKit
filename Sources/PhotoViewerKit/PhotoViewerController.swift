import UIKit

/// Presents the viewer's paging, zoom, and dismissal surfaces directly from UIKit.
@MainActor
public final class PhotoViewerController: UIViewController {
    private let navigation: PhotoViewerNavigationController
    private let bridge = PhotoViewerChromeBridge()
    private let items: [PhotoViewerItem]
    private let configureBars: (PhotoViewerGalleryController, Int) -> Void
    private let pipeline: PhotoImagePipeline
    private let sourceFrame: CGRect?
    private let onLoadFailure: ((URL, any Error) -> Void)?
    private let onDismiss: (() -> Void)?
    private var chromeEntered = false
    private var chromeVisible = true
    private var dismissRequest = 0
    public var onSelectionChanged: ((Int) -> Void)?
    public private(set) var selectedIndex: Int

    public convenience init(
        images: [URL],
        selection: Int = 0,
        title: String = "",
        headerStyle: PhotoViewerHeaderStyle = .photos,
        controls: PhotoViewerControls? = nil,
        sourceFrame: CGRect? = nil,
        shareURL: URL? = nil,
        externalURL: URL? = nil,
        externalActionTitle: String = "Open Original",
        externalActionSystemImage: String = "safari",
        imageLoader: PhotoViewerImageLoader? = nil,
        onLoadFailure: ((URL, any Error) -> Void)? = nil,
        sharesImage: Bool = false,
        shareItems: ((PhotoViewerItem) -> [Any])? = nil,
        moreMenu: PhotoViewerMenuProvider? = nil,
        toolbar: PhotoViewerToolbarProvider? = nil,
        layout: PhotoViewerLayout? = nil,
        layoutProvider: PhotoViewerLayoutProvider? = nil,
        headerAppearance: PhotoViewerHeaderAppearance = .init(),
        onDismiss: (() -> Void)? = nil
    ) {
        self.init(
            items: images.map { PhotoViewerItem(url: $0) }, selection: selection,
            title: title, headerStyle: headerStyle, controls: controls,
            sourceFrame: sourceFrame, shareURL: shareURL, externalURL: externalURL,
            externalActionTitle: externalActionTitle, externalActionSystemImage: externalActionSystemImage,
            imageLoader: imageLoader, onLoadFailure: onLoadFailure,
            sharesImage: sharesImage, shareItems: shareItems, moreMenu: moreMenu, toolbar: toolbar, layout: layout, layoutProvider: layoutProvider,
            headerAppearance: headerAppearance, onDismiss: onDismiss
        )
    }

    public init(
        items: [PhotoViewerItem],
        selection: Int = 0,
        title: String = "",
        headerStyle: PhotoViewerHeaderStyle = .photos,
        controls: PhotoViewerControls? = nil,
        sourceFrame: CGRect? = nil,
        shareURL: URL? = nil,
        externalURL: URL? = nil,
        externalActionTitle: String = "Open Original",
        externalActionSystemImage: String = "safari",
        imageLoader: PhotoViewerImageLoader? = nil,
        onLoadFailure: ((URL, any Error) -> Void)? = nil,
        sharesImage: Bool = false,
        shareItems: ((PhotoViewerItem) -> [Any])? = nil,
        moreMenu: PhotoViewerMenuProvider? = nil,
        toolbar: PhotoViewerToolbarProvider? = nil,
        layout: PhotoViewerLayout? = nil,
        layoutProvider: PhotoViewerLayoutProvider? = nil,
        headerAppearance: PhotoViewerHeaderAppearance = .init(),
        onDismiss: (() -> Void)? = nil
    ) {
        self.items = items
        selectedIndex = min(max(selection, 0), max(items.count - 1, 0))
        self.sourceFrame = sourceFrame
        self.onLoadFailure = onLoadFailure
        self.onDismiss = onDismiss
        pipeline = imageLoader.map { PhotoImagePipeline(loader: $0) } ?? .shared
        navigation = PhotoViewerNavigationController(galleryController: PhotoViewerGalleryController())
        configureBars = { gallery, index in
            let item = items.indices.contains(index) ? items[index] : nil
            gallery.updateBars(
                title: item?.title ?? title, subtitle: item?.subtitle, headerStyle: headerStyle,
                controls: controls ?? .photos(externalSystemImage: externalActionSystemImage),
                selection: index, imageCount: items.count, shareURL: shareURL,
                sharesImage: sharesImage,
                shareItems: shareItems.flatMap { provider in item.map { item in { provider(item) } } },
                moreMenu: moreMenu.flatMap { provider in item.map { item in { [weak gallery] in provider(item, gallery?.galleryView.selectedImage) } } },
                toolbar: toolbar.flatMap { provider in item.map { item in { [weak gallery] in provider(item, gallery?.galleryView.selectedImage) } } },
                externalURL: externalURL, externalActionTitle: externalActionTitle,
                externalActionSystemImage: externalActionSystemImage,
                layout: layout, layoutProvider: layoutProvider, headerAppearance: headerAppearance, item: item
            )
        }
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalPresentationCapturesStatusBarAppearance = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override var childForStatusBarHidden: UIViewController? { navigation }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        addChild(navigation)
        view.addSubview(navigation.view)
        navigation.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            navigation.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            navigation.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            navigation.view.topAnchor.constraint(equalTo: view.topAnchor),
            navigation.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        navigation.didMove(toParent: self)
        let gallery = navigation.galleryController
        let surface = gallery.galleryView
        surface.imagePipeline = pipeline
        surface.onLoadFailure = onLoadFailure
        surface.setMetadata(items)
        surface.onSelectionChanged = { [weak self] index in
            guard let self else { return }
            self.selectedIndex = index
            self.updatePresentation()
            self.onSelectionChanged?(index)
        }
        surface.onEntranceCompleted = { [weak self] in
            self?.chromeEntered = true
            self?.updatePresentation()
        }
        surface.onSingleTap = { [weak self] in
            guard let self else { return }
            self.chromeVisible.toggle()
            self.updatePresentation()
        }
        surface.onImageLoaded = { [weak gallery] in gallery?.refreshSharing() }
        gallery.onDismissRequested = { [weak self] in
            guard let self else { return }
            self.dismissRequest += 1
            self.updatePresentation()
        }
        surface.onDismissed = { [weak self] in
            guard let self else { return }
            self.dismiss(animated: false, completion: self.onDismiss)
        }
        bridge.attach(navigationController: navigation, navigationBar: navigation.navigationBar)
        updatePresentation()
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            navigation.galleryController.galleryView.prepareForRemoval()
            bridge.detach(navigationController: navigation, navigationBar: navigation.navigationBar)
        }
    }

    private func updatePresentation() {
        let visible = chromeEntered && chromeVisible
        let gallery = navigation.galleryController
        configureBars(gallery, selectedIndex)
        gallery.galleryView.configure(
            images: items.map(\.url), selection: selectedIndex, sourceFrame: sourceFrame,
            chromeVisible: visible, dismissRequest: dismissRequest,
            reduceMotion: UIAccessibility.isReduceMotionEnabled, chromeBridge: bridge
        )
        bridge.setVisible(visible, animated: chromeEntered)
    }

    /// Presents without an additional system modal animation.
    public func present(from presenter: UIViewController) {
        presenter.present(self, animated: false)
    }
}
