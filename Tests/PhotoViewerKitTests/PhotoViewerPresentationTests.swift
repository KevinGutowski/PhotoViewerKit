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
        XCTAssertTrue(allViews(viewer.view).contains { ($0 as? UILabel)?.text == "1 of 1" })
    }

    func testCustomToolbarAndMenuKeepCountClearOfControls() async throws {
        var stripFrames: [CGRect] = []
        for showsCount in [false, true] {
            var controls = PhotoViewerControls.photos()
            controls.showsPositionLabel = showsCount
            let viewer = PhotoViewerController(
                images: [URL(string: "https://example.com/controls.png")!], controls: controls,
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
            let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.text == "1 of 1" })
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
}
