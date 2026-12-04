import SwiftUI
import UIKit
import XCTest
@testable import PhotoViewerKit

@MainActor
final class PhotoViewerPresentationTests: XCTestCase {
    private func mount(_ viewer: PhotoViewerController) async -> UIWindow {
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        viewer.present(from: root)
        viewer.view.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(150))
        return window
    }

    private func allViews(_ view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(allViews)
    }

    private func navigation(in root: UIViewController) -> UINavigationController? {
        if let nav = root as? UINavigationController { return nav }
        return root.children.lazy.compactMap { self.navigation(in: $0) }.first
    }

    private func close(_ viewer: PhotoViewerController) throws {
        let nav = try XCTUnwrap(navigation(in: viewer))
        let item = try XCTUnwrap(nav.topViewController?.navigationItem.leftBarButtonItem)
        let action = try XCTUnwrap(item.action)
        (item.target as? NSObject)?.perform(action)
    }

    private func expectDismissal(_ expectation: XCTestExpectation, from viewer: PhotoViewerController) throws {
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController as? PhotoViewerGalleryController)
        gallery.galleryView.onDismissed = { expectation.fulfill() }
    }

    func testPagingDoesNotResizeTheZoomScrollView() throws {
        let surface = PhotoViewerGalleryView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in }
        surface.imagePipeline = PhotoImagePipeline(loader: { _ in image })
        defer { surface.prepareForRemoval() }

        let urls = [URL(fileURLWithPath: "/first.png"), URL(fileURLWithPath: "/second.png")]
        let bridge = PhotoViewerChromeBridge()
        surface.configure(images: urls, selection: 0, sourceFrame: nil, chromeVisible: true,
                          dismissRequest: 0, reduceMotion: false, chromeBridge: bridge)

        let pager = try XCTUnwrap(surface.subviews.compactMap { $0 as? UIScrollView }.first { $0.isPagingEnabled })
        let page = try XCTUnwrap(pager.subviews.first { view in
            allViews(view).contains { ($0 as? UIScrollView)?.maximumZoomScale ?? 1 > 1 }
        })
        let zoom = try XCTUnwrap(allViews(page).compactMap { $0 as? UIScrollView }.first)
        page.setNeedsLayout()
        page.layoutIfNeeded()
        let originalFrame = zoom.frame
        XCTAssertEqual(originalFrame.size, surface.bounds.size)

        // Deliver a scroll callback while the page is waiting for its resize layout.
        page.bounds.size.width += 40
        surface.scrollViewDidScroll(pager)
        XCTAssertEqual(zoom.frame, originalFrame)

        page.setNeedsLayout()
        page.layoutIfNeeded()
        XCTAssertEqual(zoom.frame, CGRect(origin: .zero, size: page.bounds.size))
    }

    func testDismissalFadesCaptionAndCountWithFilmstripAndRestoresOnCancel() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { _ in }
        let items = (1...3).map { PhotoViewerItem(url: URL(fileURLWithPath: "/fade-\($0).png"), caption: "Caption") }
        let surface = PhotoViewerGalleryView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        surface.imagePipeline = PhotoImagePipeline(loader: { _ in image })
        surface.setMetadata(items)
        let window = UIWindow(frame: surface.bounds)
        let root = UIViewController()
        root.view = surface
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { surface.prepareForRemoval(); window.isHidden = true }
        let entered = expectation(description: "Gallery entrance completed")
        surface.onEntranceCompleted = { entered.fulfill() }
        let bridge = PhotoViewerChromeBridge()
        surface.configure(images: items.map(\.url), selection: 0, sourceFrame: nil, chromeVisible: true,
                          dismissRequest: 0, reduceMotion: true, chromeBridge: bridge)
        surface.setPositionLabel(text: "1 of 3", accessibilityLabel: "Photo 1 of 3", visible: true)
        surface.layoutIfNeeded()
        await fulfillment(of: [entered], timeout: 3)
        let strip = try XCTUnwrap(surface.subviews.first { String(describing: type(of: $0)).contains("FilmstripView") })
        let caption = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Caption" })
        let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "1 of 3" })
        let pan = DismissalTestPan()
        let handler = NSSelectorFromString("handleDismissalPan:")
        XCTAssertEqual(strip.alpha, 1)
        XCTAssertEqual(caption.alpha, 1)
        XCTAssertEqual(count.alpha, 1)
        pan.phase = .began
        surface.perform(handler, with: pan)

        for distance: CGFloat in [70, 160, 20, 0] {
            pan.phase = .changed
            pan.offset.y = distance
            surface.perform(handler, with: pan)
            XCTAssertEqual(caption.alpha, strip.alpha, accuracy: 0.001)
            XCTAssertEqual(count.alpha, strip.alpha, accuracy: 0.001)
            if distance == 160 {
                XCTAssertEqual(strip.alpha, 0)
                XCTAssertTrue(caption.accessibilityElementsHidden)
                XCTAssertTrue(count.accessibilityElementsHidden)
            }
        }

        pan.offset.y = 160
        surface.perform(handler, with: pan)
        let restored = expectation(description: "Cancelled dismissal restores accessories")
        surface.onDismissalInteractionChanged = { active in if !active { restored.fulfill() } }
        pan.phase = .cancelled
        surface.perform(handler, with: pan)
        await fulfillment(of: [restored], timeout: 3)
        XCTAssertEqual(strip.alpha, 1)
        XCTAssertEqual(caption.alpha, 1)
        XCTAssertEqual(count.alpha, 1)
        XCTAssertFalse(caption.accessibilityElementsHidden)
        XCTAssertFalse(count.accessibilityElementsHidden)
    }

    func testUnzoomedImageRejectsPanEvenIfRecognizerIsReenabled() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { _ in }
        let viewer = PhotoViewerController(images: [URL(fileURLWithPath: "/pan-test.png")],
                                          imageLoader: { _ in image })
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let zoom = try XCTUnwrap(allViews(viewer.view).compactMap { $0 as? UIScrollView }
            .first { $0.maximumZoomScale > 1 })
        XCTAssertEqual(zoom.zoomScale, zoom.minimumZoomScale)
        XCTAssertGreaterThan(zoom.contentSize.width, 0)

        // A recognizer's enabled flag can change during UIScrollView updates.
        // Begin-time validation must still reserve unzoomed drags for the gallery.
        zoom.panGestureRecognizer.isEnabled = true
        XCTAssertFalse(zoom.gestureRecognizerShouldBegin(zoom.panGestureRecognizer))
    }

    func testImagePanWorksWhenZoomedAndStopsAfterReset() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { _ in }
        let viewer = PhotoViewerController(images: [URL(fileURLWithPath: "/zoom-reset-test.png")],
                                          imageLoader: { _ in image })
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let zoom = try XCTUnwrap(allViews(viewer.view).compactMap { $0 as? UIScrollView }
            .first { $0.maximumZoomScale > 1 })

        zoom.setZoomScale(2.5, animated: false)
        XCTAssertEqual(zoom.zoomScale, 2.5)
        XCTAssertTrue(zoom.gestureRecognizerShouldBegin(zoom.panGestureRecognizer))

        zoom.setZoomScale(zoom.minimumZoomScale, animated: false)
        zoom.panGestureRecognizer.isEnabled = true
        XCTAssertFalse(zoom.gestureRecognizerShouldBegin(zoom.panGestureRecognizer))
    }

    func testFailedOpeningReportsFailureOffersRetryAndCloses() async throws {
        let url = URL(string: "https://example.com/failure.png")!
        let failure = expectation(description: "Failure reported")
        let dismissed = expectation(description: "Viewer dismissed")
        let viewer = PhotoViewerController(
            images: [url],
            imageLoader: { _ in throw URLError(.cannotDecodeContentData) },
            onLoadFailure: { failedURL, _ in
                XCTAssertEqual(failedURL, url)
                failure.fulfill()
            },
            onDismiss: { dismissed.fulfill() }
        )
        let window = await mount(viewer)
        defer { window.isHidden = true }
        await fulfillment(of: [failure], timeout: 3)
        let retry = allViews(viewer.view).compactMap { $0 as? UIButton }.first { $0.title(for: .normal) == "Retry" }
        XCTAssertNotNil(retry)
        let spinners = allViews(viewer.view).compactMap { $0 as? UIActivityIndicatorView }
        XCTAssertFalse(spinners.contains(where: \.isAnimating))
        try expectDismissal(dismissed, from: viewer)
        try close(viewer)
        await fulfillment(of: [dismissed], timeout: 3)
        viewer.dismiss(animated: false)
    }

    func testCloseWorksWhileOpeningImageIsStillLoading() async throws {
        let dismissed = expectation(description: "Closed during loading")
        var resume: CheckedContinuation<UIImage, any Error>?
        let viewer = PhotoViewerController(
            images: [URL(string: "https://example.com/slow.png")!],
            imageLoader: { _ in
                try await withCheckedThrowingContinuation { resume = $0 }
            },
            onDismiss: { dismissed.fulfill() }
        )
        let window = await mount(viewer)
        defer { window.isHidden = true }
        for _ in 0..<100 where resume == nil { await Task.yield() }
        let continuation = try XCTUnwrap(resume)
        try expectDismissal(dismissed, from: viewer)
        try close(viewer)
        await fulfillment(of: [dismissed], timeout: 3)
        // Finishing a discarded load must not reopen or dismiss another viewer.
        continuation.resume(throwing: URLError(.cancelled))
        await Task.yield()
        viewer.dismiss(animated: false)
    }

    func testRetryReplacesFailureWithImage() async throws {
        let failure = expectation(description: "First attempt failed")
        var attempts = 0
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        }
        let viewer = PhotoViewerController(
            images: [URL(string: "https://example.com/retry.png")!],
            imageLoader: { _ in
                attempts += 1
                if attempts == 1 { throw URLError(.timedOut) }
                return image
            },
            onLoadFailure: { _, _ in failure.fulfill() }
        )
        let window = await mount(viewer)
        defer {
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
        await fulfillment(of: [failure], timeout: 3)
        let retry = try XCTUnwrap(allViews(viewer.view).compactMap { $0 as? UIButton }.first { $0.title(for: .normal) == "Retry" })
        retry.sendActions(for: .touchUpInside)
        for _ in 0..<100 {
            if allViews(viewer.view).compactMap({ $0 as? UIImageView }).contains(where: { $0.image === image }) { break }
            await Task.yield()
        }
        XCTAssertEqual(attempts, 2)
        XCTAssertTrue(allViews(viewer.view).compactMap { $0 as? UIImageView }.contains(where: { $0.image === image }))
        XCTAssertFalse(allViews(viewer.view).compactMap { $0 as? UIActivityIndicatorView }.contains(where: \.isAnimating))
    }

    func testEmptyGalleryIsClosable() async throws {
        let dismissed = expectation(description: "Empty viewer dismissed")
        let viewer = PhotoViewerController(images: [], onDismiss: { dismissed.fulfill() })
        let window = await mount(viewer)
        defer { window.isHidden = true }
        try expectDismissal(dismissed, from: viewer)
        try close(viewer)
        await fulfillment(of: [dismissed], timeout: 3)
    }

    func testAccessibilityEscapeWorksDuringLoading() async throws {
        let dismissed = expectation(description: "Escape dismissed the loading viewer")
        var resume: CheckedContinuation<UIImage, any Error>?
        let viewer = PhotoViewerController(
            images: [URL(string: "https://example.com/escape.png")!],
            imageLoader: { _ in try await withCheckedThrowingContinuation { resume = $0 } },
            onDismiss: { dismissed.fulfill() }
        )
        let window = await mount(viewer)
        defer { window.isHidden = true }
        for _ in 0..<100 where resume == nil { await Task.yield() }
        let continuation = try XCTUnwrap(resume)
        try expectDismissal(dismissed, from: viewer)
        XCTAssertTrue(try XCTUnwrap(navigation(in: viewer)?.topViewController).accessibilityPerformEscape())
        await fulfillment(of: [dismissed], timeout: 3)
        continuation.resume(throwing: URLError(.cancelled))
    }

    func testEdgeSwipeDismissesDuringLoadingAndAfterFailure() async throws {
        for fails in [false, true] {
            let viewer = PhotoViewerController(
                images: [URL(string: "https://example.com/edge.png")!],
                imageLoader: { _ in
                    if fails { throw URLError(.cannotDecodeContentData) }
                    try await Task.sleep(for: .seconds(30))
                    throw CancellationError()
                }
            )
            let window = await mount(viewer)
            let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController as? PhotoViewerGalleryController)
            let edge = try XCTUnwrap(gallery.galleryView.gestureRecognizers?.first { $0 is UIScreenEdgePanGestureRecognizer })
            XCTAssertTrue(gallery.galleryView.gestureRecognizerShouldBegin(edge))
            let dismissed = expectation(description: fails ? "Edge dismissed failure" : "Edge dismissed loading")
            try expectDismissal(dismissed, from: viewer)
            let surface = gallery.galleryView
            surface.updateEdgeDismissal(state: .began, translation: 0, velocity: 0)
            surface.updateEdgeDismissal(state: .changed, translation: 120, velocity: 0)
            surface.updateEdgeDismissal(state: .ended, translation: 120, velocity: 800)
            await fulfillment(of: [dismissed], timeout: 3)
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
    }

    func testCancelledEdgeSwipeRestoresLoadingViewer() async throws {
        let viewer = PhotoViewerController(
            images: [URL(string: "https://example.com/cancel-edge.png")!],
            imageLoader: { _ in try await Task.sleep(for: .seconds(30)); throw CancellationError() }
        )
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController as? PhotoViewerGalleryController)
        let surface = gallery.galleryView
        let dismissed = expectation(description: "Cancelled edge must not dismiss")
        dismissed.isInverted = true
        try expectDismissal(dismissed, from: viewer)
        surface.updateEdgeDismissal(state: .began, translation: 0, velocity: 0)
        surface.updateEdgeDismissal(state: .changed, translation: 40, velocity: 0)
        surface.updateEdgeDismissal(state: .cancelled, translation: 40, velocity: 0)
        await fulfillment(of: [dismissed], timeout: 0.4)
        XCTAssertEqual(surface.alpha, 1)
        XCTAssertEqual(surface.transform, .identity)
        let closed = expectation(description: "Close still works after cancelled edge")
        try expectDismissal(closed, from: viewer)
        try close(viewer)
        await fulfillment(of: [closed], timeout: 3)
    }

    func testDefaultOverflowIsHiddenAndHeaderDoesNotRepeatCount() async throws {
        let viewer = PhotoViewerController(images: [URL(string: "https://example.com/plain.png")!],
                                            title: "Gallery", headerStyle: .system,
                                            imageLoader: { _ in UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in } },
                                            sharesImage: true)
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController)
        XCTAssertNil(gallery.navigationItem.rightBarButtonItem)
        if #available(iOS 26.0, *) { XCTAssertNil(gallery.navigationItem.subtitle) }
        XCTAssertTrue(allViews(viewer.view).filter { ($0 as? UILabel)?.text == "1 of 1" }.allSatisfy(\.isHidden))
    }

    func testCustomToolbarAndMenuKeepCountClearOfControls() async throws {
        var stripFrames: [CGRect] = []
        for showsCount in [false, true] {
            var controls = PhotoViewerControls.photos()
            controls.showsPositionLabel = showsCount
            let viewer = PhotoViewerController(
                images: [URL(string: "https://example.com/controls.png")!, URL(string: "https://example.com/controls-2.png")!], controls: controls,
                imageLoader: { _ in UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in } },
                sharesImage: true,
                moreMenu: { _, _ in UIMenu(children: [UIAction(title: "Copy") { _ in }, UIAction(title: "Hide") { _ in }]) },
                toolbar: { _, _ in
                    PhotoViewerToolbar(centerItems: ["heart", "info.circle", "slider.horizontal.3"].map {
                        UIBarButtonItem(image: UIImage(systemName: $0), style: .plain, target: nil, action: nil)
                    }, trailingItems: [UIBarButtonItem(systemItem: .trash)])
                }
            )
            let window = await mount(viewer)
            let nav = try XCTUnwrap(navigation(in: viewer))
            try await Task.sleep(for: .milliseconds(400))
            let gallery = try XCTUnwrap(nav.topViewController as? PhotoViewerGalleryController)
            let surface = gallery.galleryView
            let strip = try XCTUnwrap(surface.subviews.first { String(describing: type(of: $0)).contains("FilmstripView") })
            stripFrames.append(strip.frame)
            XCTAssertEqual(strip.frame.height, 32)
            XCTAssertEqual(strip.frame.minX, 4)
            XCTAssertEqual(gallery.navigationItem.rightBarButtonItem?.menu?.children.count, 2)
            XCTAssertEqual(gallery.toolbarItems?.first?.accessibilityLabel, "Share photo")
            let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "1 of 2" })
            if showsCount {
                XCTAssertGreaterThanOrEqual(surface.bounds.height - count.frame.maxY, 64)
                XCTAssertGreaterThanOrEqual(count.frame.minY - strip.frame.maxY, 10)
            }
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
        XCTAssertGreaterThan(stripFrames[0].minY, stripFrames[1].minY)
        XCTAssertEqual(stripFrames[0].size, stripFrames[1].size)
    }

    func testToolbarInsetChangesKeepAccessoriesStationary() async throws {
        let names: [String] = ["First", "Second"]
        let items = names.enumerated().map { index, name in
            PhotoViewerItem(url: URL(string: "https://example.com/stable-\(index).png")!, title: name,
                            caption: "\(name) caption", accessibilityLabel: name)
        }
        for showsCount in [false, true] {
            var controls = PhotoViewerControls.photos()
            controls.showsPositionLabel = showsCount
            let viewer = PhotoViewerController(items: items, controls: controls,
                imageLoader: { _ in UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in } },
                sharesImage: true,
                toolbar: { _, _ in PhotoViewerToolbar(centerItems: [UIBarButtonItem(systemItem: .action)]) })
            let window = await mount(viewer)
            try await Task.sleep(for: .milliseconds(400))
            let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController as? PhotoViewerGalleryController)
            let surface = gallery.galleryView
            let strip = try XCTUnwrap(surface.subviews.first { String(describing: type(of: $0)).contains("FilmstripView") })
            let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "1 of 2" })
            let caption = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "First caption" }, "Initial captions: \(surface.subviews.compactMap { ($0 as? UILabel)?.text })")
            let originalStrip = strip.frame, originalCount = count.frame, originalCaption = caption.frame
            gallery.additionalSafeAreaInsets.bottom = 10
            surface.setNeedsLayout()
            surface.layoutIfNeeded()
            XCTAssertEqual(caption.text, "First caption")
            XCTAssertEqual(strip.frame, originalStrip)
            XCTAssertEqual(count.frame, originalCount)
            XCTAssertEqual(caption.frame, originalCaption)
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
    }

    func testFooterUsesBottomSafeAreaWhenNoBottomControlsExist() async throws {
        let items = [PhotoViewerItem(url: URL(string: "https://example.com/footer.png")!, caption: "Caption"),
                     PhotoViewerItem(url: URL(string: "https://example.com/footer-2.png")!)]
        let loader: PhotoViewerImageLoader = { _ in
            UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in }
        }
        for showsCount in [false, true] {
            var minimal = PhotoViewerControls.minimal
            minimal.showsPositionLabel = showsCount
            var standard = PhotoViewerControls.photos()
            standard.showsPositionLabel = showsCount
            let viewers = [
                PhotoViewerController(items: items, controls: minimal, imageLoader: loader),
                PhotoViewerController(items: items, controls: standard, imageLoader: loader, sharesImage: true, layout: .navigationBar),
                PhotoViewerController(items: items, controls: standard, imageLoader: loader, sharesImage: true, layout: .photos)
            ]
            var positions: [(strip: CGRect, count: CGRect, caption: CGRect)] = []
            for (index, viewer) in viewers.enumerated() {
                let window = await mount(viewer)
                defer { viewer.dismiss(animated: false); window.isHidden = true }
                let nav = try XCTUnwrap(navigation(in: viewer))
                let gallery = try XCTUnwrap(nav.topViewController as? PhotoViewerGalleryController)
                let surface = gallery.galleryView
                surface.layoutIfNeeded()
                let strip = try XCTUnwrap(surface.subviews.first { String(describing: type(of: $0)).contains("FilmstripView") })
                let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "1 of 2" })
                let caption = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "Caption" })
                positions.append((strip.frame, count.frame, caption.frame))
                if index < 2 {
                    XCTAssertTrue(gallery.toolbarItems?.isEmpty ?? true)
                    let bottom = showsCount ? count.frame.maxY : strip.frame.maxY
                    let gap: CGFloat = if #available(iOS 26.0, *) { 18 } else { 8 }
                    XCTAssertEqual(bottom, surface.bounds.height - max(window.safeAreaInsets.bottom, 12) - gap, accuracy: 0.5)
                }
            }
            XCTAssertEqual(positions[0].strip, positions[1].strip)
            XCTAssertEqual(positions[0].count, positions[1].count)
            XCTAssertEqual(positions[0].caption, positions[1].caption)
            let toolbarSpace: CGFloat = if #available(iOS 26.0, *) { 42 } else { 44 }
            XCTAssertEqual(positions[0].strip.minY - positions[2].strip.minY, toolbarSpace, accuracy: 0.5)
            if showsCount { XCTAssertEqual(positions[0].count.minY - positions[2].count.minY, toolbarSpace, accuracy: 0.5) }
            XCTAssertEqual(positions[0].caption.minY - positions[2].caption.minY, toolbarSpace, accuracy: 0.5)
        }
    }

    func testRepeatedBarUpdatesPreserveNativeItemsAndHeaderConfiguration() throws {
        let gallery = PhotoViewerGalleryController()
        gallery.loadViewIfNeeded()
        func update(title: String = "Title", appearance: PhotoViewerHeaderAppearance = .init()) {
            gallery.updateBars(title: title, subtitle: "Subtitle", headerStyle: .photos,
                controls: .photos(), selection: 0, imageCount: 1,
                shareURL: URL(string: "https://example.com/share")!, sharesImage: false, shareItems: nil,
                externalURL: nil, externalActionTitle: "Open Original", externalActionSystemImage: "safari",
                headerAppearance: appearance)
        }
        update()
        let close = try XCTUnwrap(gallery.navigationItem.leftBarButtonItem)
        let share = try XCTUnwrap(gallery.toolbarItems?.first)
        let header = gallery.navigationItem.titleView as? UIButton
        let configuration = header?.configuration
        for _ in 0..<20 { update() }
        XCTAssertTrue(gallery.navigationItem.leftBarButtonItem === close)
        XCTAssertTrue(gallery.toolbarItems?.first === share)
        if #available(iOS 26.0, *) {
            XCTAssertEqual(header?.configuration, configuration)
            update(title: "Updated", appearance: .init(titleFont: .systemFont(ofSize: 21)))
            XCTAssertEqual(header?.configuration?.title, "Updated")
            XCTAssertNotEqual(header?.configuration, configuration)
        }
    }

    func testSwiftUIFullScreenCoverPublishesSelectionAndDismissal() async throws {
        let state = SwiftUICoverState()
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in }
        let items = [
            PhotoViewerItem(url: URL(string: "https://example.com/cover-first.png")!, title: "First"),
            PhotoViewerItem(url: URL(string: "https://example.com/cover-second.png")!, title: "Second")
        ]
        let host = UIHostingController(rootView: SwiftUICoverHarness(state: state, items: items, loader: { _ in image }))
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { host.dismiss(animated: false); window.isHidden = true }
        try await Task.sleep(for: .milliseconds(50))
        do {
            state.isPresented = true
            try await Task.sleep(for: .milliseconds(500))
            let cover = try XCTUnwrap(host.presentedViewController)
            let nav = try XCTUnwrap(navigation(in: cover))
            let gallery = try XCTUnwrap(nav.topViewController as? PhotoViewerGalleryController)
            XCTAssertFalse(nav.isNavigationBarHidden)
            XCTAssertFalse(nav.isToolbarHidden)
            let header = try XCTUnwrap(gallery.navigationItem.titleView)
            let share = try XCTUnwrap(gallery.toolbarItems?.first { $0.accessibilityLabel == "Share photo" })
            XCTAssertTrue(share.isEnabled)
            let next = try XCTUnwrap(allViews(gallery.view).compactMap { $0 as? UIButton }.first {
                $0.accessibilityLabel?.contains("Photo 2 of 2") == true
            })
            // The package test runner has no UIApplicationMain to dispatch UIControl events.
            for target in next.allTargets {
                for action in next.actions(forTarget: target, forControlEvent: .touchUpInside) ?? [] {
                    (target as? NSObject)?.perform(NSSelectorFromString(action), with: next)
                }
            }
            try await Task.sleep(for: .milliseconds(400))
            XCTAssertEqual(state.selection, 1)
            XCTAssertTrue(gallery.navigationItem.titleView === header)
            if #available(iOS 26.0, *) {
                XCTAssertEqual((header as? UIButton)?.configuration?.title, "Second")
            }
            gallery.onDismissRequested?()
            try await Task.sleep(for: .milliseconds(900))
            XCTAssertFalse(state.isPresented)
        }
    }

    func testImageSharingDoesNotRequireAShareURL() async throws {
        let url = URL(string: "data:image/png;base64,unused")!
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in }
        let viewer = PhotoViewerController(images: [url], imageLoader: { _ in image }, sharesImage: true)
        let window = await mount(viewer)
        defer {
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController)
        for _ in 0..<100 {
            if gallery.toolbarItems?.first(where: { $0.accessibilityLabel == "Share photo" })?.isEnabled == true { break }
            await Task.yield()
        }
        let share = try XCTUnwrap(gallery.toolbarItems?.first(where: { $0.accessibilityLabel == "Share photo" }))
        XCTAssertEqual(share.accessibilityLabel, "Share photo")
        XCTAssertTrue(share.isEnabled)
        let items = try XCTUnwrap(gallery as? PhotoViewerGalleryController).activityItems()
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items.first as? UIImage === image)
    }

    func testItemTitleCaptionAndAltTextArePresented() async throws {
        let url = URL(string: "https://example.com/metadata.png")!
        let viewer = PhotoViewerController(
            items: [PhotoViewerItem(url: url, title: "Mountain", subtitle: "Landscapes", caption: "Sunset over the ridge", accessibilityLabel: "Snow-covered mountain at sunset")],
            title: "Album", headerStyle: .system,
            imageLoader: { _ in
                UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { _ in }
            }
        )
        let window = await mount(viewer)
        defer {
            viewer.dismiss(animated: false)
            window.isHidden = true
        }
        XCTAssertEqual(navigation(in: viewer)?.topViewController?.navigationItem.title, "Mountain")
        if #available(iOS 26.0, *) {
            XCTAssertEqual(navigation(in: viewer)?.topViewController?.navigationItem.subtitle, "Landscapes")
        }
        XCTAssertTrue(allViews(viewer.view).contains { ($0 as? UILabel)?.text == "Sunset over the ridge" })
        XCTAssertTrue(allViews(viewer.view).contains { $0.accessibilityLabel == "Snow-covered mountain at sunset" })
    }
    func testNavigationPresetPlacesShareOnlyAtTopRight() async throws {
        let viewer = PhotoViewerController(images: [], shareURL: URL(string: "https://example.com/photo")!, layout: .navigationBar)
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let nav = try XCTUnwrap(navigation(in: viewer))
        let gallery = try XCTUnwrap(nav.topViewController)
        XCTAssertEqual(gallery.navigationItem.rightBarButtonItems?.map(\.accessibilityLabel), ["Share photo"])
        XCTAssertTrue(gallery.toolbarItems?.isEmpty ?? true)
        XCTAssertTrue(nav.isToolbarHidden)
        XCTAssertTrue(gallery.navigationItem.rightBarButtonItem?.isEnabled == true)
    }

    func testExplicitLayoutDoesNotInjectActionsAndPreservesCustomItems() async throws {
        let favorite = UIBarButtonItem(title: "Favorite", primaryAction: UIAction { _ in })
        favorite.tintColor = .systemPink
        let viewer = PhotoViewerController(images: [], sharesImage: true,
            layout: .init(leadingNavigationItems: [.close], trailingNavigationItems: [.custom(favorite)],
                          toolbarItems: [.fixedSpace(14), .custom(UIBarButtonItem(title: "Info", primaryAction: UIAction { _ in }))]))
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController)
        XCTAssertTrue(gallery.navigationItem.rightBarButtonItem === favorite)
        XCTAssertEqual(favorite.tintColor, .systemPink)
        XCTAssertEqual(gallery.toolbarItems?.count, 2)
        XCTAssertEqual(gallery.toolbarItems?.first?.width, 14)
        XCTAssertFalse((gallery.toolbarItems ?? []).contains { $0.accessibilityLabel == "Share photo" })
    }

    func testShareCanAppearInBothBarsWithoutReusingAnItem() async throws {
        let viewer = PhotoViewerController(images: [], sharesImage: true,
            layout: .init(leadingNavigationItems: [.close], trailingNavigationItems: [.share], toolbarItems: [.share]))
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController)
        let top = try XCTUnwrap(gallery.navigationItem.rightBarButtonItem)
        let bottom = try XCTUnwrap(gallery.toolbarItems?.first)
        XCTAssertFalse(top === bottom)
        XCTAssertEqual(top.accessibilityLabel, bottom.accessibilityLabel)
        XCTAssertFalse(top.isEnabled) // No image loaded, but Close remains available.
        XCTAssertFalse(bottom.isEnabled)
        XCTAssertEqual(gallery.navigationItem.leftBarButtonItem?.accessibilityLabel, "Close photos")
    }

    func testProviderReceivesSelectionAndEmbedsCustomTitleAndOverlay() async throws {
        let label = UILabel()
        label.text = "Custom header"
        let overlay = UIViewController()
        var context: PhotoViewerContext?
        let viewer = PhotoViewerController(items: [.init(url: URL(string: "https://example.com/custom.png")!, title: "Metadata")],
            imageLoader: { _ in throw URLError(.fileDoesNotExist) },
            layoutProvider: { current in
                context = current
                return .init(leadingNavigationItems: [.close], titleView: label, overlayController: overlay,
                             showsFilmstrip: false, showsCaption: false, accessoryBottomInset: 80)
            })
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let gallery = try XCTUnwrap(navigation(in: viewer)?.topViewController as? PhotoViewerGalleryController)
        XCTAssertEqual(context?.item?.title, "Metadata")
        XCTAssertEqual(context?.selection, 0)
        XCTAssertEqual(context?.imageCount, 1)
        XCTAssertFalse(context?.canShare ?? true)
        XCTAssertTrue(gallery.navigationItem.titleView === label)
        XCTAssertTrue(overlay.parent === gallery)
        XCTAssertTrue(overlay.view.superview === gallery.galleryView.customChromeContainer)
        gallery.refreshSharing()
        XCTAssertEqual(gallery.children.filter { $0 === overlay }.count, 1)
        var didDismiss = false
        gallery.onDismissRequested = { didDismiss = true }
        context?.dismiss()
        XCTAssertTrue(didDismiss)
        gallery.updateBars(title: "Reset", headerStyle: .photos, controls: .photos(), selection: 0, imageCount: 0,
                           shareURL: nil, sharesImage: false, shareItems: nil,
                           externalURL: nil, externalActionTitle: "Open Original", externalActionSystemImage: "safari")
        XCTAssertNil(overlay.parent)
        XCTAssertNil(overlay.view.superview)
    }

    func testSystemHeaderFontOverridesAndResetsToDefaults() async throws {
        guard #available(iOS 26.0, *) else { return }
        let viewer = PhotoViewerController(images: [], title: "Title", headerStyle: .system,
            headerAppearance: .init(titleFont: .systemFont(ofSize: 24, weight: .bold),
                                    subtitleFont: .systemFont(ofSize: 12), titleColor: .systemYellow,
                                    scalesFontsForContentSizeCategory: false))
        let window = await mount(viewer)
        defer { viewer.dismiss(animated: false); window.isHidden = true }
        let nav = try XCTUnwrap(navigation(in: viewer))
        let gallery = try XCTUnwrap(nav.topViewController as? PhotoViewerGalleryController)
        XCTAssertEqual((nav.navigationBar.standardAppearance.titleTextAttributes[.font] as? UIFont)?.pointSize, 24)
        XCTAssertEqual(nav.navigationBar.standardAppearance.titleTextAttributes[.foregroundColor] as? UIColor, .systemYellow)
        gallery.updateBars(title: "Default", headerStyle: .system, controls: .photos(), selection: 0, imageCount: 0,
                           shareURL: nil, sharesImage: false, shareItems: nil,
                           externalURL: nil, externalActionTitle: "Open Original", externalActionSystemImage: "safari")
        XCTAssertEqual((nav.navigationBar.standardAppearance.titleTextAttributes[.font] as? UIFont)?.pointSize, UIFont.preferredFont(forTextStyle: .headline).pointSize)
        XCTAssertEqual(nav.navigationBar.standardAppearance.titleTextAttributes[.foregroundColor] as? UIColor, .white)
    }

    func testPhotosHeaderCustomFontsAndControllerAreReleased() async throws {
        guard #available(iOS 26.0, *) else { return }
        weak var releasedGallery: PhotoViewerGalleryController?
        do {
            let gallery = PhotoViewerGalleryController()
            releasedGallery = gallery
            gallery.loadViewIfNeeded()
            gallery.updateBars(title: "Title", subtitle: "Subtitle", headerStyle: .photos, controls: .photos(), selection: 0, imageCount: 0,
                shareURL: nil, sharesImage: false, shareItems: nil,
                externalURL: nil, externalActionTitle: "Open Original", externalActionSystemImage: "safari",
                headerAppearance: .init(titleFont: .systemFont(ofSize: 22), subtitleFont: .systemFont(ofSize: 12),
                                        scalesFontsForContentSizeCategory: false))
            let button = try XCTUnwrap(gallery.navigationItem.titleView as? UIButton)
            let transform = try XCTUnwrap(button.configuration?.titleTextAttributesTransformer)
            XCTAssertEqual(transform(AttributeContainer()).font?.pointSize, 22)
        }
        XCTAssertNil(releasedGallery)
    }

    func testHeaderFontsScaleWithDynamicTypeUnlessOptedOut() {
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let font = UIFont.systemFont(ofSize: 18)
        let appearance = PhotoViewerHeaderAppearance(titleFont: font)
        XCTAssertGreaterThan(appearance.font(font, style: .headline, traits: traits)!.pointSize, 18)
        let fixed = PhotoViewerHeaderAppearance(titleFont: font, scalesFontsForContentSizeCategory: false)
        XCTAssertEqual(fixed.font(font, style: .headline, traits: traits)?.pointSize, 18)
    }

}


@MainActor
private final class DismissalTestPan: UIPanGestureRecognizer {
    var phase: UIGestureRecognizer.State = .possible
    var offset = CGPoint.zero
    override var state: UIGestureRecognizer.State {
        get { phase }
        set { phase = newValue }
    }
    override func translation(in view: UIView?) -> CGPoint { offset }
    override func velocity(in view: UIView?) -> CGPoint { .zero }
    override func location(in view: UIView?) -> CGPoint { CGPoint(x: 150, y: 300) }
}

@MainActor
private final class SwiftUICoverState: ObservableObject {
    @Published var isPresented = false
    @Published var selection = 0
}

@MainActor
private struct SwiftUICoverHarness: View {
    @ObservedObject var state: SwiftUICoverState
    let items: [PhotoViewerItem]
    let loader: PhotoViewerImageLoader

    var body: some View {
        Color.clear
            .fullScreenCover(isPresented: $state.isPresented) {
                PhotoViewer(items: items, selection: $state.selection,
                    onDismiss: { state.isPresented = false }, imageLoader: loader, sharesImage: true)
            }
            .transaction { $0.disablesAnimations = true }
    }
}
