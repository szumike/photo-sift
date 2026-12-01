import CoreGraphics
import CoreImage
import Foundation
import ImageIO

public enum ImageLoaderError: Error, Sendable {
    case noSource(id: String)
    case decodingFailed(URL)
    case noRaw(id: String)
}

/// Decodes images for the UI. Always applies the EXIF orientation.
/// The RAW is decoded only by `rawPreview(for:maxPixelSize:)`; otherwise a RAW-only photo uses the preview embedded in the ARW.
public actor ImageLoader {
    public enum Kind: Hashable, Sendable {
        case thumbnail
        case preview
        case full
    }

    private struct Key: Hashable {
        let id: String
        let kind: Kind
    }

    public static let thumbnailMaxPixelSize = 320
    public static let defaultPreviewMaxPixelSize = 2560

    private let previewMaxPixelSize: Int
    private let cacheByteLimit: Int
    private let thumbnailCacheLimit: Int
    private var items: [String: PhotoItem] = [:]
    private var cache: [Key: CGImage] = [:]
    private var recency: [Key] = []
    /// The one prefetch queue: decodes its photos one after another; a new `prefetch(ids:)` cancels it.
    private var prefetchTask: Task<Void, Never>?
    /// Decodes in progress, so two requests for the same image share one decode.
    private var inFlight: [Key: Task<CGImage, Error>] = [:]
    private var rawCache: [String: CGImage] = [:]
    private var rawRecency: [String] = []
    private let rawCacheLimit = 4
    private static let rawContext = CIContext()

    /// Number of reads served from the cache.
    public private(set) var cacheHitCount = 0
    /// Number of images currently cached.
    public var cachedCount: Int { cache.count }
    /// Memory held by cached previews and full-resolution decodes (thumbnails not counted).
    public var cachedBytes: Int {
        cache.reduce(0) { total, entry in entry.key.kind == .thumbnail ? total : total + Self.byteCount(entry.value) }
    }

    /// 1 GiB: about 60 previews or 10 full-resolution 24 MP decodes.
    public static let defaultCacheByteLimit = 1 << 30

    /// - Parameters:
    ///   - cacheByteLimit: memory kept for previews and full-resolution decodes together; the least recently used
    ///     go first. Decoded pixels take 4 bytes each (a 24 MP photo is about 96 MB, a 2560 px preview about 17 MB).
    ///   - thumbnailCacheLimit: thumbnails kept; counted separately so grid scrolling cannot evict previews.
    public init(
        previewMaxPixelSize: Int = ImageLoader.defaultPreviewMaxPixelSize,
        cacheByteLimit: Int = ImageLoader.defaultCacheByteLimit,
        thumbnailCacheLimit: Int = 1024
    ) {
        self.previewMaxPixelSize = previewMaxPixelSize
        self.cacheByteLimit = max(1, cacheByteLimit)
        self.thumbnailCacheLimit = max(1, thumbnailCacheLimit)
    }

    /// Registers the photos that `prefetch(ids:)` can resolve. Drops cached images of photos that are gone.
    public func setItems(_ photos: [PhotoItem]) {
        items = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        for key in cache.keys where items[key.id] == nil { remove(key) }
    }

    public func thumbnail(for item: PhotoItem) async throws -> CGImage {
        try await image(for: item, kind: .thumbnail)
    }

    /// Screen-sized preview. For a RAW-only photo it comes from the thumbnail embedded in the ARW.
    public func preview(for item: PhotoItem) async throws -> CGImage {
        try await image(for: item, kind: .preview)
    }

    /// Full resolution (for 100% zoom). A RAW-only photo is limited to its embedded preview.
    public func fullResolution(for item: PhotoItem) async throws -> CGImage {
        try await image(for: item, kind: .full)
    }

    /// A real RAW decode (`CIRAWFilter`, as-shot settings, no Photo Sift edit) scaled so its longest side is at most
    /// `maxPixelSize`. Slow, so it is never prefetched; the last few results are cached.
    public func rawPreview(for item: PhotoItem, maxPixelSize: Int) async throws -> CGImage {
        guard let url = item.rawURL else { throw ImageLoaderError.noRaw(id: item.id) }
        let key = "\(item.id)@\(maxPixelSize)"
        if let cached = rawCache[key] {
            cacheHitCount += 1
            rawRecency.removeAll { $0 == key }
            rawRecency.append(key)
            return cached
        }
        let decoded = try await Self.decodeRaw(url, maxPixelSize: maxPixelSize)
        rawCache[key] = decoded
        rawRecency.removeAll { $0 == key }
        rawRecency.append(key)
        while rawRecency.count > rawCacheLimit { rawCache[rawRecency.removeFirst()] = nil }
        return decoded
    }

    /// Warms the preview cache in the background, one photo at a time in the given order (unknown ids are ignored).
    /// A new call cancels the previous queue: photos it has not started are skipped, so fast browsing does not
    /// pile up decodes. Photos on screen (`preview`, `fullResolution`) never wait for this queue; a photo the queue
    /// is decoding right now is shared, not decoded twice.
    public func prefetch(ids: [String]) {
        prefetchTask?.cancel()
        let queue = ids.compactMap { items[$0] }
        prefetchTask = Task(priority: .utility) { [weak self] in
            for item in queue {
                guard !Task.isCancelled, let self else { return }
                _ = try? await self.preview(for: item)
            }
        }
    }

    // MARK: - Private

    /// Decodes off the actor, so several images (e.g. both photos of the comparison) decode in parallel.
    private func image(for item: PhotoItem, kind: Kind) async throws -> CGImage {
        let key = Key(id: item.id, kind: kind)
        if let cached = cache[key] {
            cacheHitCount += 1
            touch(key)
            return cached
        }
        if let pending = inFlight[key] { return try await pending.value }
        let previewMaxPixelSize = previewMaxPixelSize
        let task = Task { try await Self.decodeOffActor(item, kind: kind, previewMaxPixelSize: previewMaxPixelSize) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        let decoded = try await task.value
        cache[key] = decoded
        touch(key)
        evict(thumbnails: kind == .thumbnail)
        return decoded
    }

    @concurrent nonisolated private static func decodeOffActor(
        _ item: PhotoItem, kind: Kind, previewMaxPixelSize: Int
    ) async throws -> CGImage {
        try decode(item, kind: kind, previewMaxPixelSize: previewMaxPixelSize)
    }

    /// Evicts least recently used images of one class: thumbnails over their count, or previews and
    /// full-resolution decodes over the byte limit. The newest image always stays, even when larger than the limit.
    private func evict(thumbnails: Bool) {
        var candidates = recency.filter { ($0.kind == .thumbnail) == thumbnails }
        if thumbnails {
            while candidates.count > thumbnailCacheLimit { remove(candidates.removeFirst()) }
            return
        }
        var total = candidates.reduce(0) { $0 + (cache[$1].map(Self.byteCount) ?? 0) }
        while total > cacheByteLimit, candidates.count > 1 {
            let oldest = candidates.removeFirst()
            total -= cache[oldest].map(Self.byteCount) ?? 0
            remove(oldest)
        }
    }

    private static func byteCount(_ image: CGImage) -> Int { image.bytesPerRow * image.height }

    private func touch(_ key: Key) {
        recency.removeAll { $0 == key }
        recency.append(key)
    }

    private func remove(_ key: Key) {
        cache[key] = nil
        recency.removeAll { $0 == key }
    }

    private static func decode(_ item: PhotoItem, kind: Kind, previewMaxPixelSize: Int) throws -> CGImage {
        guard let url = item.jpegURL ?? item.rawURL else { throw ImageLoaderError.noSource(id: item.id) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { throw ImageLoaderError.decodingFailed(url) }

        var options: [CFString: Any] = [kCGImageSourceCreateThumbnailWithTransform: true]
        if item.isRawOnly {
            // Embedded preview only: `...Always` would force decoding the RAW.
            options[kCGImageSourceCreateThumbnailFromImageIfAbsent] = true
        } else {
            // `...Always` for JPEG: an embedded EXIF thumbnail is far too small.
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
        }

        let maxPixelSize: Int
        switch kind {
        case .thumbnail: maxPixelSize = thumbnailMaxPixelSize
        case .preview: maxPixelSize = previewMaxPixelSize
        case .full: maxPixelSize = fullPixelSize(of: source)
        }
        options[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize

        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw ImageLoaderError.decodingFailed(url) }
        return image
    }

    @concurrent nonisolated private static func decodeRaw(_ url: URL, maxPixelSize: Int) async throws -> CGImage {
        guard let filter = CIRAWFilter(imageURL: url) else { throw ImageLoaderError.decodingFailed(url) }
        let native = filter.nativeSize
        let longest = max(native.width, native.height)
        if longest > 0 { filter.scaleFactor = Float(min(1, Double(maxPixelSize) / longest)) }
        guard let output = filter.outputImage,
              let image = rawContext.createCGImage(output, from: output.extent)
        else { throw ImageLoaderError.decodingFailed(url) }
        return image
    }

    private static func fullPixelSize(of source: CGImageSource) -> Int {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
        return max(width, height, 1)
    }
}
