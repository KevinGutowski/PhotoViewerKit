import UIKit
import XCTest
@testable import PhotoViewerKit

@MainActor
final class PhotoViewerAccessoryLayoutTests: XCTestCase {
    func testAccessoryLayoutCollapsesMissingElements() throws {
        for imageCount in [0, 1, 3] {
            for showsFilmstrip in [false, true] {
                for showsCount in [false, true] {
                    for showsCaption in [false, true] {
                        for hasToolbar in [false, true] {
                            let surface = PhotoViewerGalleryView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
                            defer { surface.prepareForRemoval() }
                            let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
                            surface.imagePipeline = PhotoImagePipeline(loader: { _ in image })
                            let items = (0..<imageCount).map {
                                PhotoViewerItem(url: URL(string: "https://example.com/accessory-\($0).png")!, caption: "Caption")
                            }
                            surface.setMetadata(items)
                            surface.configureAccessories(showsFilmstrip: showsFilmstrip, showsCaption: showsCaption,
                                                         reservesToolbar: hasToolbar, bottomInset: 7)
                            surface.setPositionLabel(text: "Count", accessibilityLabel: "Count", visible: showsCount)
                            surface.configure(images: items.map(\.url), selection: 0, sourceFrame: nil,
                                chromeVisible: true, dismissRequest: 0, reduceMotion: true, chromeBridge: PhotoViewerChromeBridge())
                            surface.layoutIfNeeded()
                            let strip = try XCTUnwrap(surface.subviews.first { String(describing: type(of: $0)).contains("FilmstripView") })
                            let count = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { ($0.accessibilityLabel == "Count" || $0.accessibilityLabel?.hasPrefix("Photo ") == true) })
                            let caption = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0 !== count })
                            let expected = [(strip, imageCount > 1 && showsFilmstrip),
                                            (count, imageCount > 1 && showsCount),
                                            (caption, imageCount > 0 && showsCaption)]
                            let context = "images=\(imageCount), strip=\(showsFilmstrip), count=\(showsCount), caption=\(showsCaption), toolbar=\(hasToolbar)"
                            for (view, visible) in expected {
                                XCTAssertEqual(view.isHidden, !visible, context)
                                if !visible { XCTAssertEqual(view.frame, .zero, context) }
                            }
                            let visible = expected.filter(\.1).map(\.0).sorted { $0.frame.minY < $1.frame.minY }
                            if let last = visible.last {
                                let gap: CGFloat = if #available(iOS 26.0, *) { 18 } else { 8 }
                                let toolbarSpace: CGFloat = if #available(iOS 26.0, *) { 42 } else { 44 }
                                XCTAssertEqual(last.frame.maxY, 844 - 12 - gap - 7 - (hasToolbar ? toolbarSpace : 0), accuracy: 0.5, context)
                                for (above, below) in zip(visible, visible.dropFirst()) {
                                    XCTAssertEqual(below.frame.minY - above.frame.maxY, above === caption ? 16 : 10, accuracy: 0.5, context)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func testEmptyCaptionsReserveNoSpaceAndCanBeRestored() throws {
        let surface = PhotoViewerGalleryView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        defer { surface.prepareForRemoval() }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { _ in }
        surface.imagePipeline = PhotoImagePipeline(loader: { _ in image })
        let url = URL(string: "https://example.com/caption.png")!
        surface.configureAccessories(showsFilmstrip: true, showsCaption: true, reservesToolbar: false, bottomInset: 0)
        surface.setPositionLabel(text: "1 of 1", accessibilityLabel: "Photo 1 of 1", visible: true)
        surface.configure(images: [url], selection: 0, sourceFrame: nil, chromeVisible: true,
                          dismissRequest: 0, reduceMotion: true, chromeBridge: PhotoViewerChromeBridge())
        for text in [nil, "", " \n\t", "Restored caption"] as [String?] {
            surface.setMetadata([PhotoViewerItem(url: url, caption: text)])
            surface.layoutIfNeeded()
            let caption = try XCTUnwrap(surface.subviews.compactMap { $0 as? UILabel }.first { $0.accessibilityLabel != "Photo 1 of 1" })
            let hasText = text == "Restored caption"
            XCTAssertEqual(caption.isHidden, !hasText)
            if hasText {
                let gap: CGFloat = if #available(iOS 26.0, *) { 18 } else { 8 }
                XCTAssertEqual(caption.frame.maxY, 844 - 12 - gap, accuracy: 0.5)
            } else { XCTAssertEqual(caption.frame, .zero) }
        }
    }

}
