import Foundation
import ImageIO
import UIKit

/// Loads a decoded image. The viewer shares concurrent requests for each URL.
/// The closure runs on the main actor and may suspend while loading or rendering.
public typealias PhotoViewerImageLoader = @MainActor (URL) async throws -> UIImage

/// Builds an app-owned native overflow menu for the selected photo.
public typealias PhotoViewerMenuProvider = @MainActor (PhotoViewerItem, UIImage?) -> UIMenu?

/// Builds native center and trailing toolbar actions for the selected photo.
public typealias PhotoViewerToolbarProvider = @MainActor (PhotoViewerItem, UIImage?) -> PhotoViewerToolbar

/// App-owned toolbar items. Sharing stays at the leading edge when custom items are supplied.
@MainActor
public struct PhotoViewerToolbar {
    public var centerItems: [UIBarButtonItem]
    public var trailingItems: [UIBarButtonItem]

    public init(centerItems: [UIBarButtonItem] = [], trailingItems: [UIBarButtonItem] = []) {
        self.centerItems = centerItems
        self.trailingItems = trailingItems
    }
}

/// A photo and its optional presentation metadata.
public struct PhotoViewerItem: Equatable, Sendable {
    public let url: URL
    public let title: String?
    public let subtitle: String?
    public let caption: String?
    public let accessibilityLabel: String?

    public init(url: URL, title: String? = nil, subtitle: String? = nil, caption: String? = nil, accessibilityLabel: String? = nil) {
        self.url = url
        self.title = title
        self.subtitle = subtitle
        self.caption = caption
        self.accessibilityLabel = accessibilityLabel
    }
}

/// Loads, shares, and retains images within one loader's cache scope.
@MainActor
final class PhotoImagePipeline {
    static let shared = PhotoImagePipeline()
    private let loader: PhotoViewerImageLoader?
    private let source: PhotoDataSource
    private var images: [URL: UIImage] = [:]
    private var imageOrder: [URL] = []
    private var thumbnails: [URL: UIImage] = [:]
    private var thumbnailOrder: [URL] = []
    private var imageTasks: [URL: Task<UIImage, Error>] = [:]
    private var thumbnailTasks: [URL: Task<UIImage, Error>] = [:]

    init(loader: PhotoViewerImageLoader? = nil, session: URLSession = .shared) {
        self.loader = loader
        source = PhotoDataSource(session: session)
    }

    func cachedImage(for url: URL) -> UIImage? {
        guard let image = images[url] else { return nil }
        imageOrder.removeAll { $0 == url }
        imageOrder.append(url)
        return image
    }

    func cancel() {
        imageTasks.values.forEach { $0.cancel() }
        thumbnailTasks.values.forEach { $0.cancel() }
    }

    func prime(_ image: UIImage, for url: URL) {
        images[url] = image
        // A new prime replaces both the full-size image and its old thumbnail.
        thumbnails[url] = nil
        thumbnailOrder.removeAll { $0 == url }
        imageOrder.removeAll { $0 == url }
        imageOrder.append(url)
        while imageOrder.count > 12 { images[imageOrder.removeFirst()] = nil }
    }

    func image(for url: URL) async throws -> UIImage {
        if let image = cachedImage(for: url) { return image }
        if let task = imageTasks[url] { return try await task.value }
        let task = Task { [loader, source] in
            if let loader {
                let image = try await loader(url)
                try Task.checkCancellation()
                guard image.size.width > 0, image.size.height > 0 else {
                    throw URLError(.cannotDecodeContentData)
                }
                return image
            }
            let decoded = try await source.image(for: url, maximumPixelSize: 4_096)
            return UIImage(cgImage: decoded.image)
        }
        imageTasks[url] = task
        defer { imageTasks[url] = nil }
        let image = try await task.value
        // An explicit prime performed during a download takes precedence.
        if let primed = cachedImage(for: url) { return primed }
        prime(image, for: url)
        return image
    }

    func thumbnail(for url: URL) async throws -> UIImage {
        if let thumbnail = thumbnails[url] {
            thumbnailOrder.removeAll { $0 == url }
            thumbnailOrder.append(url)
            return thumbnail
        }
        if let task = thumbnailTasks[url] { return try await task.value }
        let task = Task { [self] in
            let image: UIImage
            if let cached = cachedImage(for: url) {
                image = cached
            } else if loader != nil || imageTasks[url] != nil {
                image = try await self.image(for: url)
            } else {
                let decoded = try await source.image(for: url, maximumPixelSize: 240)
                return UIImage(cgImage: decoded.image)
            }
            let scale = min(1, 240 / max(image.size.width, image.size.height))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(
                size: CGSize(width: image.size.width * scale, height: image.size.height * scale),
                format: format
            ).image { _ in
                image.draw(in: CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale))
            }
        }
        thumbnailTasks[url] = task
        defer { thumbnailTasks[url] = nil }
        let image = try await task.value
        thumbnails[url] = image
        thumbnailOrder.removeAll { $0 == url }
        thumbnailOrder.append(url)
        while thumbnailOrder.count > 48 { thumbnails[thumbnailOrder.removeFirst()] = nil }
        return image
    }
}

private struct DecodedPhoto: @unchecked Sendable {
    let image: CGImage
}

private actor PhotoDataSource {
    private let session: URLSession
    private var requests: [URL: Task<Data, Error>] = [:]

    init(session: URLSession) {
        self.session = session
    }

    func image(for url: URL, maximumPixelSize: Int) async throws -> DecodedPhoto {
        let data = try await data(for: url)
        let decode = Task.detached(priority: .userInitiated) {
            try Self.decode(data, maximumPixelSize: maximumPixelSize)
        }
        defer { decode.cancel() }
        return try await decode.value
    }

    private func data(for url: URL) async throws -> Data {
        if let request = requests[url] { return try await request.value }
        let request = Task { [session] in
            switch url.scheme?.lowercased() {
            case "file":
                return try await Task.detached { try Data(contentsOf: url) }.value
            case "data":
                return try Self.decodeDataURL(url)
            case "http", "https":
                let request = URLRequest(url: url, timeoutInterval: 30)
                let (data, response) = try await session.data(for: request)
                try Task.checkCancellation()
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                return data
            default:
                throw URLError(.unsupportedURL)
            }
        }
        requests[url] = request
        defer { requests[url] = nil }
        return try await request.value
    }

    private nonisolated static func decodeDataURL(_ url: URL) throws -> Data {
        let text = url.absoluteString
        guard let comma = text.firstIndex(of: ",") else {
            throw URLError(.badURL)
        }
        if text[..<comma].lowercased().hasSuffix(";base64") {
            guard let payload = String(text[text.index(after: comma)...]).removingPercentEncoding,
                  let data = Data(base64Encoded: payload) else { throw URLError(.cannotDecodeContentData) }
            return data
        }
        // Percent-encoded payloads may contain arbitrary binary bytes.
        var bytes: [UInt8] = []
        let encoded = Array(text[text.index(after: comma)...].utf8)
        var index = 0
        while index < encoded.count {
            if encoded[index] == 37 {
                guard index + 2 < encoded.count,
                      let value = UInt8(String(bytes: encoded[(index + 1)...(index + 2)], encoding: .utf8) ?? "", radix: 16) else {
                    throw URLError(.badURL)
                }
                bytes.append(value)
                index += 3
            } else {
                bytes.append(encoded[index])
                index += 1
            }
        }
        return Data(bytes)
    }

    private nonisolated static func decode(_ data: Data, maximumPixelSize: Int) throws -> DecodedPhoto {
        try Task.checkCancellation()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0 else { throw URLError(.cannotDecodeContentData) }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw URLError(.cannotDecodeContentData)
        }
        return DecodedPhoto(image: image)
    }
}
