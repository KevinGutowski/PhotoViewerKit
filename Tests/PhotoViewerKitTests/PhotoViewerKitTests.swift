import Foundation
import SwiftUI
import XCTest
@testable import PhotoViewerKit

final class PhotoViewerKitTests: XCTestCase {
    @MainActor
    func testPublicInitializerAcceptsURLBackedGallery() {
        var selection = 0
        let viewer = PhotoViewer(
            images: [URL(string: "https://example.com/photo.jpg")!],
            selection: Binding(get: { selection }, set: { selection = $0 }),
            title: "Gallery"
        )
        XCTAssertEqual(selection, 0)
        XCTAssertEqual(viewer.headerStyle, .photos)
        XCTAssertEqual(viewer.controls, .photos())
    }

    @MainActor
    func testPublicInitializerAcceptsSystemHeaderStyle() {
        var selection = 0
        let viewer = PhotoViewer(
            images: [URL(string: "https://example.com/photo.jpg")!],
            selection: Binding(get: { selection }, set: { selection = $0 }),
            title: "Gallery",
            headerStyle: .system
        )
        XCTAssertEqual(viewer.headerStyle, .system)
    }

    @MainActor
    func testMinimalControlsHideOptionalChromeAndUseCloseIcon() {
        var selection = 0
        let viewer = PhotoViewer(
            images: [URL(string: "https://example.com/photo.jpg")!],
            selection: Binding(get: { selection }, set: { selection = $0 }),
            controls: .minimal
        )

        XCTAssertEqual(viewer.controls.closeSystemImage, "xmark")
        XCTAssertFalse(viewer.controls.showsHeader)
        XCTAssertNil(viewer.controls.moreSystemImage)
        XCTAssertNil(viewer.controls.shareSystemImage)
        XCTAssertNil(viewer.controls.externalSystemImage)
        XCTAssertTrue(viewer.controls.showsPositionLabel)
    }

    func testControlIconsCanBeHiddenOrOverridden() {
        let controls = PhotoViewerControls(
            closeSystemImage: "multiply",
            showsHeader: false,
            moreSystemImage: nil,
            shareSystemImage: "paperplane",
            externalSystemImage: nil,
            showsPositionLabel: false
        )

        XCTAssertEqual(controls.closeSystemImage, "multiply")
        XCTAssertEqual(controls.shareSystemImage, "paperplane")
        XCTAssertNil(controls.moreSystemImage)
        XCTAssertFalse(controls.showsPositionLabel)
    }

    @MainActor
    func testExistingTrailingDismissClosureStillCompilesAndRuns() throws {
        var dismissed = false
        let viewer = PhotoViewer(images: [], selection: .constant(0)) {
            dismissed = true
        }
        try XCTUnwrap(viewer.onDismiss)()
        XCTAssertTrue(dismissed)
    }
}
