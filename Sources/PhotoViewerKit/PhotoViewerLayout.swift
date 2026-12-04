import UIKit

/// A built-in action, spacer, or app-owned native item. Navigation arrays use
/// UIKit ordering: the first trailing item sits nearest the trailing edge.
@MainActor
public enum PhotoViewerBarItem {
    case close
    case share
    case more
    case openOriginal
    case flexibleSpace
    case fixedSpace(CGFloat)
    case custom(UIBarButtonItem)
}

/// The selected photo and reusable viewer actions for custom controls.
@MainActor
public struct PhotoViewerContext {
    public let item: PhotoViewerItem?
    public let image: UIImage?
    public let selection: Int
    public let imageCount: Int
    public let canShare: Bool
    public let canOpenOriginal: Bool
    public let share: () -> Void
    public let dismiss: () -> Void
    public let openOriginal: () -> Void
}

public typealias PhotoViewerLayoutProvider = @MainActor (PhotoViewerContext) -> PhotoViewerLayout

/// Complete native bar contents, with optional app-owned title and overlay views.
/// An explicit layout replaces automatic button placement; nothing is appended.
@MainActor
public struct PhotoViewerLayout {
    public var leadingNavigationItems: [PhotoViewerBarItem]
    public var trailingNavigationItems: [PhotoViewerBarItem]
    public var toolbarItems: [PhotoViewerBarItem]
    public var titleView: UIView?
    public var overlayController: UIViewController?
    public var showsHeader: Bool
    public var showsFilmstrip: Bool
    public var showsCaption: Bool
    public var showsPositionLabel: Bool?
    /// Extra space beneath the filmstrip/count for app-owned overlay controls.
    public var accessoryBottomInset: CGFloat

    public init(
        leadingNavigationItems: [PhotoViewerBarItem] = [],
        trailingNavigationItems: [PhotoViewerBarItem] = [],
        toolbarItems: [PhotoViewerBarItem] = [],
        titleView: UIView? = nil,
        overlayController: UIViewController? = nil,
        showsHeader: Bool = true,
        showsFilmstrip: Bool = true,
        showsCaption: Bool = true,
        showsPositionLabel: Bool? = nil,
        accessoryBottomInset: CGFloat = 0
    ) {
        self.leadingNavigationItems = leadingNavigationItems
        self.trailingNavigationItems = trailingNavigationItems
        self.toolbarItems = toolbarItems
        self.titleView = titleView
        self.overlayController = overlayController
        self.showsHeader = showsHeader
        self.showsFilmstrip = showsFilmstrip
        self.showsCaption = showsCaption
        self.showsPositionLabel = showsPositionLabel
        self.accessoryBottomInset = accessoryBottomInset
    }

    /// Close and More above; Share and optional Open Original below.
    public static var photos: Self {
        Self(leadingNavigationItems: [.close], trailingNavigationItems: [.more],
             toolbarItems: [.share, .flexibleSpace, .openOriginal])
    }

    /// Share at the top trailing edge, with no bottom toolbar.
    public static var navigationBar: Self {
        Self(leadingNavigationItems: [.close], trailingNavigationItems: [.share, .more, .openOriginal])
    }

    public static var minimal: Self {
        Self(leadingNavigationItems: [.close], showsHeader: false)
    }
}

/// Header typography for either built-in header style. Custom base fonts scale
/// with Dynamic Type unless `scalesFontsForContentSizeCategory` is disabled.
@MainActor
public struct PhotoViewerHeaderAppearance: Equatable {
    public var titleFont: UIFont?
    public var subtitleFont: UIFont?
    public var titleColor: UIColor?
    public var subtitleColor: UIColor?
    public var maximumWidth: CGFloat
    public var scalesFontsForContentSizeCategory: Bool

    public init(titleFont: UIFont? = nil, subtitleFont: UIFont? = nil,
                titleColor: UIColor? = nil, subtitleColor: UIColor? = nil,
                maximumWidth: CGFloat = 250, scalesFontsForContentSizeCategory: Bool = true) {
        self.titleFont = titleFont
        self.subtitleFont = subtitleFont
        self.titleColor = titleColor
        self.subtitleColor = subtitleColor
        self.maximumWidth = maximumWidth
        self.scalesFontsForContentSizeCategory = scalesFontsForContentSizeCategory
    }

    func font(_ font: UIFont?, style: UIFont.TextStyle, traits: UITraitCollection) -> UIFont? {
        guard let font else { return nil }
        return scalesFontsForContentSizeCategory
            ? UIFontMetrics(forTextStyle: style).scaledFont(for: font, compatibleWith: traits) : font
    }
}
