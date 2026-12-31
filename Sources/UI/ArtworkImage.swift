import AppKit
import ImageIO
import SwiftUI

struct ArtworkRequest: Hashable, Sendable {
    let url: URL
    let pixelLimit: Int

    // Retina sizes. Both playback layouts and the tint sampler share one cover.
    init(url: URL, points: CGFloat) {
        self.url = url
        pixelLimit = points <= 38 ? 76 : points <= 64 ? 128 : 264
    }

    var key: NSString { "\(pixelLimit):\(url.absoluteString)" as NSString }

    func thumbnail(from data: Data) -> CGImage? {
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelLimit,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Shared album-art cache. Decoded images live in memory so rows that scroll or
/// re-render show art instantly; raw responses go to a disk-backed URLCache so
/// art survives relaunches. Concurrent requests for one URL share a download.
@MainActor
final class ArtworkCache {
    static let shared = ArtworkCache()

    private let memory = NSCache<NSString, CGImage>()
    private var downloads: [URL: Task<Data?, Never>] = [:]
    private var decodes: [ArtworkRequest: Task<CGImage?, Never>] = [:]
    private let session: URLSession

    init() {
        memory.totalCostLimit = 12 * 1_024 * 1_024
        memory.countLimit = 400

        let configuration = URLSessionConfiguration.default
        let cachesDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        configuration.urlCache = URLCache(
            memoryCapacity: 2 * 1_024 * 1_024,
            diskCapacity: 100 * 1_024 * 1_024,
            directory: cachesDirectory?.appendingPathComponent("Spotlightify/Artwork", isDirectory: true)
        )
        // Spotify image URLs are content-addressed, so a cached copy never goes stale.
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: configuration)
    }

    func cachedImage(for request: ArtworkRequest) -> CGImage? {
        memory.object(forKey: request.key)
    }

    func image(for request: ArtworkRequest) async -> CGImage? {
        if let cached = cachedImage(for: request) { return cached }
        if let task = decodes[request] { return await task.value }

        let task = Task<CGImage?, Never> {
            guard let data = await download(request.url) else { return nil }
            return await Task.detached(priority: .userInitiated) {
                request.thumbnail(from: data)
            }.value
        }
        decodes[request] = task
        defer { decodes[request] = nil }
        guard let image = await task.value else { return nil }
        memory.setObject(image, forKey: request.key, cost: image.bytesPerRow * image.height)
        return image
    }

    private func download(_ url: URL) async -> Data? {
        if let existing = downloads[url] { return await existing.value }
        let task = Task<Data?, Never> {
            guard let (data, response) = try? await session.data(from: url),
                  let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode
            else { return nil }
            return data
        }
        downloads[url] = task
        defer { downloads[url] = nil }
        return await task.value
    }
}

struct ArtworkImage: View {
    let url: URL?
    var size: CGFloat
    var cornerRadius: CGFloat = 9
    var isCircular = false
    /// Crop to the guide-map lobe instead of a rounded square.
    var isLobe = false
    var placeholderSymbol = "music.note"
    var placeholderFill: Color = .overlayInk.opacity(0.07)
    var placeholderInk: Color = .inkFaint

    @State private var loaded: (request: ArtworkRequest, image: CGImage)?
    private var request: ArtworkRequest? { url.map { ArtworkRequest(url: $0, points: size) } }

    var body: some View {
        ZStack {
            if let image = displayedImage {
                Image(decorative: image, scale: 2)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholderFill
                    .overlay {
                        Image(systemName: placeholderSymbol)
                            .font(.system(size: max(11, size * 0.3), weight: .medium))
                            .foregroundStyle(placeholderInk)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(clip)
        .task(id: request) {
            guard !Task.isCancelled, loaded?.request != request else { return }
            if loaded != nil { loaded = nil }
            guard let request else { return }
            if let image = await ArtworkCache.shared.image(for: request), !Task.isCancelled {
                loaded = (request, image)
            }
        }
    }

    private var clip: AnyShape {
        if isLobe { return AnyShape(LobeShape()) }
        if isCircular { return AnyShape(Circle()) }
        return AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var displayedImage: CGImage? {
        guard let request else { return nil }
        if let loaded, loaded.request == request {
            return loaded.image
        }
        return ArtworkCache.shared.cachedImage(for: request)
    }
}
