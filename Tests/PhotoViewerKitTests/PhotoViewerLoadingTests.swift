import Foundation
import Testing
import UIKit
@testable import PhotoViewerKit

@MainActor
struct PhotoViewerLoadingTests {
    private func image(_ color: UIColor = .red, size: CGSize = CGSize(width: 40, height: 20)) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    @Test func fileAndDataURLsLoadWithoutHTTPResponses() async throws {
        let data = try #require(image().pngData())
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let base64 = try #require(URL(string: "data:image/png;base64," + data.base64EncodedString()))
        let encoded = data.map { String(format: "%%%02X", $0) }.joined()
        let percent = try #require(URL(string: "data:image/png," + encoded))
        let pipeline = PhotoImagePipeline()
        for url in [file, base64, percent] {
            let full = try await pipeline.image(for: url)
            let thumbnail = try await pipeline.thumbnail(for: url)
            #expect(full.size.width > 0 && thumbnail.size.height > 0)
        }
    }

    @Test func malformedDataAndMissingFilesThrow() async {
        let pipeline = PhotoImagePipeline()
        let urls = [
            URL(string: "data:image/png;base64,not-an-image")!,
            URL(string: "data:image/png,%FF%00")!,
            FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            URL(string: "unsupported://image")!
        ]
        for url in urls {
            await #expect(throws: (any Error).self) { try await pipeline.image(for: url) }
        }
    }

    @Test func primedImageSuppliesThumbnailAndLatestPrimeWins() async throws {
        var loads = 0
        let pipeline = PhotoImagePipeline { _ in
            loads += 1
            throw URLError(.cannotLoadFromNetwork)
        }
        let url = URL(string: "https://example.com/" + UUID().uuidString)!
        let first = image()
        let replacement = image(.blue)
        pipeline.prime(first, for: url)
        let thumbnail = try await pipeline.thumbnail(for: url)
        #expect(thumbnail.size.width > 0 && loads == 0)
        pipeline.prime(replacement, for: url)
        let result = try await pipeline.image(for: url)
        #expect(result === replacement)
        #expect(loads == 0)
    }

    @Test func customLoadersForTheSameURLHaveSeparateCaches() async throws {
        let url = URL(string: "https://example.com/" + UUID().uuidString)!
        let red = image()
        let blue = image(.blue)
        let first = PhotoImagePipeline { _ in red }
        let second = PhotoImagePipeline { _ in blue }
        #expect(try await first.image(for: url) === red)
        #expect(try await second.image(for: url) === blue)
    }

    @Test func fullImageAndThumbnailShareAnInFlightCustomLoad() async throws {
        let url = URL(string: "https://example.com/" + UUID().uuidString)!
        var loads = 0
        var continuation: CheckedContinuation<UIImage, any Error>?
        let pipeline = PhotoImagePipeline { _ in
            loads += 1
            return try await withCheckedThrowingContinuation { continuation = $0 }
        }
        let full = Task { try await pipeline.image(for: url) }
        let thumbnail = Task { try await pipeline.thumbnail(for: url) }
        for _ in 0..<100 where continuation == nil { await Task.yield() }
        let pending = try #require(continuation)
        pending.resume(returning: image())
        _ = try await full.value
        _ = try await thumbnail.value
        #expect(loads == 1)
    }

    @Test func failuresAreNotCachedAndCanBeRetried() async throws {
        var attempts = 0
        let expected = image()
        let pipeline = PhotoImagePipeline { _ in
            attempts += 1
            if attempts == 1 { throw URLError(.timedOut) }
            return expected
        }
        let url = URL(string: "https://example.com/" + UUID().uuidString)!
        await #expect(throws: URLError.self) { try await pipeline.image(for: url) }
        #expect(try await pipeline.image(for: url) === expected)
        #expect(attempts == 2)
    }

    @Test func defaultLoaderRejectsHTTPFailuresAndAcceptsImages() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PhotoStubURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let pipeline = PhotoImagePipeline(session: session)
        let data = try #require(image().pngData())
        for status in [200, 403, 404, 500] {
            let url = URL(string: "https://example.com/" + UUID().uuidString)!
            PhotoStubURLProtocol.responses.set(url, status: status, data: data)
            if status == 200 {
                #expect(try await pipeline.image(for: url).size.width > 0)
            } else {
                await #expect(throws: URLError.self) { try await pipeline.image(for: url) }
            }
        }
    }

    @Test func defaultDecodingCapsTheLongestDimension() async throws {
        let large = image(size: CGSize(width: 4_400, height: 10))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try #require(large.pngData()).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let result = try await PhotoImagePipeline().image(for: file)
        #expect(max(result.size.width, result.size.height) == 4_096)
    }

    @Test func asyncPrimePropagatesFailures() async {
        await #expect(throws: (any Error).self) {
            try await PhotoViewer.prime(URL(string: "data:image/png;base64,invalid")!)
        }
    }
}

private final class PhotoStubURLProtocol: URLProtocol, @unchecked Sendable {
    static let responses = Responses()

    final class Responses: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [URL: (Int, Data)] = [:]
        func set(_ url: URL, status: Int, data: Data) {
            lock.lock()
            defer { lock.unlock() }
            values[url] = (status, data)
        }
        func take(_ url: URL) -> (Int, Data)? {
            lock.lock()
            defer { lock.unlock() }
            return values.removeValue(forKey: url)
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let (status, data) = Self.responses.take(url),
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
