import Foundation
import CoreGraphics

/// Content-relative horizontal motion for an aspect-fit photo inside a paging window.
public enum PhotoPagingParallax {
    public static func offset(for imageFrame: CGRect, in viewport: CGRect, displayScale: CGFloat) -> CGFloat {
        guard imageFrame.width > 0, viewport.width > 0,
              imageFrame.intersects(viewport),
              displayScale.isFinite, displayScale > 0 else { return 0 }

        let factor: CGFloat = 0.125
        let offset: CGFloat
        if imageFrame.width < viewport.width {
            // Narrow photos stay still until an edge leaves the viewport.
            let leading = min((imageFrame.minX - viewport.minX) / imageFrame.width, 0)
            let trailing = max((imageFrame.maxX - viewport.maxX) / imageFrame.width, 0)
            offset = -(leading + trailing) * viewport.width * factor
        } else {
            offset = -(imageFrame.midX - viewport.midX) * factor
        }
        guard offset.isFinite else { return 0 }
        return (offset * displayScale).rounded() / displayScale
    }
}
