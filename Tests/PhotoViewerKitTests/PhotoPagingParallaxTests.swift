import Foundation
import CoreGraphics
import Testing
@testable import PhotoViewerKit

struct PhotoPagingParallaxTests {
    private let viewport = CGRect(x: 0, y: 0, width: 400, height: 800)

    @Test func fullWidthPhotosCounterMoveAndReturnToRest() {
        #expect(offset(CGRect(x: -200, y: 200, width: 400, height: 300)) == 25)
        #expect(offset(CGRect(x: 200, y: 200, width: 400, height: 300)) == -25)
        #expect(offset(CGRect(x: 0, y: 200, width: 400, height: 300)) == 0)
    }

    @Test func narrowPhotosMoveOnlyAfterAnEdgeLeavesTheViewport() {
        #expect(offset(CGRect(x: 100, y: 0, width: 200, height: 800)) == 0)
        #expect(offset(CGRect(x: 0, y: 0, width: 200, height: 800)) == 0)
        #expect(offset(CGRect(x: -100, y: 0, width: 200, height: 800)) == 25)
        #expect(offset(CGRect(x: 300, y: 0, width: 200, height: 800)) == -25)
    }

    @Test func usesTheScrollingViewportRatherThanAnImageIndex() {
        let image = CGRect(x: 440, y: 0, width: 400, height: 800)
        let shiftedViewport = CGRect(x: 240, y: 0, width: 400, height: 800)
        #expect(PhotoPagingParallax.offset(for: image, in: shiftedViewport, displayScale: 3) == -25)
    }

    @Test func offscreenOrEmptyPhotosHaveNoOffset() {
        #expect(offset(CGRect(x: 440, y: 0, width: 400, height: 800)) == 0)
        #expect(offset(.zero) == 0)
        #expect(PhotoPagingParallax.offset(for: viewport, in: .zero, displayScale: 3) == 0)
    }

    @Test func offsetsAlignToDisplayPixels() {
        let image = CGRect(x: -101, y: 0, width: 400, height: 800)
        #expect(PhotoPagingParallax.offset(for: image, in: viewport, displayScale: 2) == 12.5)
        #expect(PhotoPagingParallax.offset(for: image, in: viewport, displayScale: 3) == 38.0 / 3)
    }

    private func offset(_ image: CGRect) -> CGFloat {
        PhotoPagingParallax.offset(for: image, in: viewport, displayScale: 3)
    }
}
