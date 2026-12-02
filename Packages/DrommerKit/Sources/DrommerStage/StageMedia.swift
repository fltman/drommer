import Accelerate
import AppKit
import ImageIO
import AVFoundation
import CoreImage.CIFilterBuiltins
import DrommerCore
import SwiftUI
import WebKit

/// Where the stage finds the talk's media while it is presented: files in a folder, by asset id. The app writes the
/// frozen talk's media there when presenting starts, so a film plays from a file and Continue finds it after a crash.
public struct StageMediaFiles: Sendable, Equatable {
    public var folder: URL
    /// Asset id → file name in `folder`.
    public var files: [String: String]

    public init(folder: URL, files: [String: String]) {
        self.folder = folder
        self.files = files
    }

    public func url(_ assetID: String) -> URL? {
        files[assetID].map { folder.appending(path: $0) }.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    public static let none = StageMediaFiles(folder: URL(fileURLWithPath: "/nonexistent"), files: [:])
}

/// Images decoded once per file, at the stage screen's size, and for the coming steps ahead of time on another thread
/// (StagePictures.prefetch, called with PresentingMedia.prepare). NSImage(contentsOf:) left the real decode to the
/// first drawing, on the main thread, as the slide came on: the stage's hitches at Next in the 250-slide run.
@MainActor
enum ImageCache {
    /// CGImages, given to SwiftUI as they are (`Image(decorative:scale:)`): an NSImage was drawn through CoreGraphics
    /// by each view that showed it, and CoreGraphics kept a 3.7 MB copy per picture and view (four per Present,
    /// 2026-11-27).
    private static var cache = PictureCache<CGImage>(costLimit: 192 * 1024 * 1024)
    private static var inFlight: Set<URL> = []
    /// Bumped by `empty()`, so a decode still out when presenting stops doesn't land in the emptied cache.
    private static var generation = 0
    /// The longest side, in pixels, a picture is decoded at: the stage screen's (set when presenting starts).
    static var maxPixelSize = 3840
    /// The stage screen's color space (set when presenting starts): pictures are decoded into it, in Core Animation's
    /// own pixel format, so drawing them converts nothing. A picture CA had to convert left its converted copy in
    /// CoreGraphics' image-data cache after the picture itself was gone: four 1280 × 720 copies (14 MB) for every
    /// Present/Stop in round 2 of 2026-11-27, whatever the talk's length.
    nonisolated(unsafe) static var colorSpace: CGColorSpace?

    static func image(_ url: URL) -> CGImage? {
        if let i = cache.value(url) { return i }
        // Not decoded ahead (the Studio, a jump past what was prefetched): decoded now, fully, and timed.
        let size = maxPixelSize, space = colorSpace
        guard let picture = StepTimings.shared.measure("decode", { decode(url, maxPixelSize: size, in: space) }) else { return nil }
        cache.insert(picture.image, for: url, cost: picture.cost)
        return picture.image
    }

    static func cached(_ url: URL) -> Bool { cache.contains(url) }
    static var cachedCount: Int { cache.count }
    static var cachedBytes: Int { cache.cost }

    /// The pictures the stage needs now and next: never evicted until the next step change names others.
    static func keep(_ urls: [URL]) { cache.keep(Set(urls)) }

    /// Presenting stopped: the decoded pictures go.
    static func empty() {
        cache.removeAll()
        inFlight = []
        generation += 1
    }

    /// Decodes these pictures on another thread and caches them, so drawing them is only drawing.
    @discardableResult
    static func prefetch(_ urls: [URL]) -> [Task<Void, Never>] {
        let size = maxPixelSize, space = colorSpace
        var tasks: [Task<Void, Never>] = []
        let started = generation
        for url in urls where !cache.contains(url) && inFlight.insert(url).inserted {   // each once
            tasks.append(Task {
                let picture = await Task.detached(priority: .userInitiated) {
                    StepTimings.shared.measure("decode.ahead") { decode(url, maxPixelSize: size, in: space) }
                }.value
                guard generation == started else { return }   // presenting stopped meanwhile
                inFlight.remove(url)
                if let picture, !cache.contains(url) {
                    cache.insert(picture.image, for: url, cost: picture.cost)
                }
            })
        }
        return tasks
    }

    struct Decoded: @unchecked Sendable {
        let image: CGImage
        /// What it holds in memory, in bytes (the cache's cost).
        var cost: Int { image.bytesPerRow * image.height }
    }

    /// The whole decode, here and now: a thumbnail no larger than the screen needs (never enlarged), turned upright,
    /// with its pixels made immediately (kCGImageSourceShouldCacheImmediately), then put into `space` as premultiplied
    /// BGRA (when given; the picture as decoded if that can't be done).
    nonisolated static func decode(_ url: URL, maxPixelSize: Int, in space: CGColorSpace? = nil) -> Decoded? {
        guard let image = thumbnail(url, maxPixelSize: maxPixelSize) else { return nil }
        return Decoded(image: space.flatMap { displayReady(image, in: $0) } ?? image)
    }

    /// The picture's pixels converted by vImage (which keeps no cache) into `space`, in the format CA draws as it is.
    ///
    /// Not converted (nil: CA draws the picture as decoded, and converts it itself, as before): a picture deeper than
    /// 8 bits per component, and an HDR one (PQ or HLG), so their depth and their highlights on an EDR screen are kept;
    /// those few keep CoreGraphics' converted copy. An 8-bit picture wider than the screen (a Display P3 photo on an
    /// sRGB screen) is converted with ColorSync's default (relative colorimetric) intent: colors outside the screen's
    /// gamut are clamped to its edge, which is what the screen could show of them anyway, never tone-mapped. On a
    /// screen as wide as the picture nothing is lost; a narrower picture on a wider screen is only re-described.
    nonisolated static func displayReady(_ image: CGImage, in space: CGColorSpace) -> CGImage? {
        if image.bitsPerComponent > 8 { return nil }
        if let own = image.colorSpace, CGColorSpaceUsesITUR_2100TF(own) { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let from = vImage_CGImageFormat(cgImage: image),
              let to = vImage_CGImageFormat(bitsPerComponent: 8, bitsPerPixel: 32, colorSpace: space, bitmapInfo: info) else { return nil }
        if image.colorSpace == space, image.bitmapInfo == info, image.bitsPerPixel == 32 { return image }   // already so
        guard let converter = try? vImageConverter.make(sourceFormat: from, destinationFormat: to),
              let source = try? vImage_Buffer(cgImage: image, format: from) else { return nil }
        defer { source.free() }
        guard var out = try? vImage_Buffer(width: Int(source.width), height: Int(source.height), bitsPerPixel: 32) else { return nil }
        defer { out.free() }
        do { try converter.convert(source: source, destination: &out) } catch { return nil }
        // The image made here, in exactly this format (vImage's createCGImage gave RGBA, 2026-11-27).
        let data = Data(bytes: out.data, count: out.rowBytes * Int(out.height))
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: Int(out.width), height: Int(out.height), bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: out.rowBytes,
                       space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    nonisolated static func thumbnail(_ url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// The stage's pictures, for the app: the screen size to decode at, and the coming steps' pictures decoded ahead.
@MainActor
public enum StagePictures {
    public static var maxPixelSize: Int {
        get { ImageCache.maxPixelSize }
        set { ImageCache.maxPixelSize = max(256, newValue) }
    }

    /// The stage screen's color space, which pictures are decoded into (nil: as they come).
    public static var colorSpace: CGColorSpace? {
        get { ImageCache.colorSpace }
        set { ImageCache.colorSpace = newValue }
    }

    /// Decodes for this screen from now on: its size in pixels and its color space.
    public static func follow(_ screen: NSScreen) {
        follow(pixels: Int(max(screen.frame.width, screen.frame.height) * screen.backingScaleFactor), colorSpace: screen.colorSpace?.cgColorSpace)
    }

    static func follow(pixels: Int, colorSpace space: CGColorSpace?) {
        maxPixelSize = pixels
        colorSpace = space
    }

    /// Decodes these pictures ahead, on another thread, each once.
    @discardableResult
    public static func prefetch(_ urls: [URL]) -> [Task<Void, Never>] { ImageCache.prefetch(urls) }

    /// This step's and the next steps' pictures: never evicted until the next call names others.
    public static func keep(_ urls: [URL]) { ImageCache.keep(urls) }

    /// What the cache holds now: pictures and bytes (for the step timer's report).
    public static var held: (count: Int, bytes: Int) { (ImageCache.cachedCount, ImageCache.cachedBytes) }

    /// Presenting stopped: the decoded pictures are let go.
    public static func empty() { ImageCache.empty() }
}

/// QR codes made on this Mac (Core Image), sharp at any size.
@MainActor
public enum QRImage {
    private static let cache = NSCache<NSString, NSImage>()

    public static func make(_ text: String) -> NSImage? {
        if let i = cache.object(forKey: text as NSString) { return i }
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 16, y: 16)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        cache.setObject(image, forKey: text as NSString)
        return image
    }
}

/// The stage's one film player (presenter-2: one video player, one audio source). The stage and the presenter's
/// preview show the same player; only the presenter's controller tells it what to play.
@MainActor
@Observable
public final class StagePlayer {
    public let player = AVPlayer()
    public private(set) var url: URL?
    /// Told when the film it shows plays to its end, with that film's file (an intro film moving the talk on).
    @ObservationIgnored public var onEnd: (@MainActor (URL) -> Void)?
    @ObservationIgnored private nonisolated(unsafe) var endWatch: NSObjectProtocol?

    public init() {
        player.actionAtItemEnd = .pause
        LiveObjects.shared.born("StagePlayer")
    }

    deinit {
        if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
        LiveObjects.shared.died("StagePlayer")
    }

    /// Shows this film (nil: none) and plays or pauses it. A new film starts from the beginning.
    public func sync(url: URL?, playing: Bool) {
        if url != self.url {
            self.url = url
            let item = url.map { AVPlayerItem(url: $0) }
            player.replaceCurrentItem(with: item)
            if let endWatch { NotificationCenter.default.removeObserver(endWatch) }
            endWatch = nil
            if let item, let url {
                endWatch = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.onEnd?(url) }
                }
            }
        }
        if playing, url != nil { player.play() } else { player.pause() }
    }

    public func stop() { sync(url: nil, playing: false) }
}

struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer
    var gravity: AVLayerVideoGravity = .resizeAspect

    /// Counted (LiveObjects), so a run sees whether film layers outlive their windows.
    final class Host: NSView {
        override init(frame: NSRect) { super.init(frame: frame); LiveObjects.shared.born("PlayerLayerView") }
        required init?(coder: NSCoder) { fatalError("not from a nib") }
        deinit { LiveObjects.shared.died("PlayerLayerView") }
    }

    func makeNSView(context: Context) -> NSView {
        let v = Host()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = gravity
        v.layer = layer
        v.wantsLayer = true
        return v
    }

    func updateNSView(_ v: NSView, context: Context) {
        (v.layer as? AVPlayerLayer)?.player = player
        (v.layer as? AVPlayerLayer)?.videoGravity = gravity
    }
}

/// A silent film looping behind a slide.
struct BackgroundFilm: NSViewRepresentable {
    let url: URL
    let playing: Bool

    final class Coordinator {
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
        var url: URL?
        init() { LiveObjects.shared.born("BackgroundFilm") }
        deinit { LiveObjects.shared.died("BackgroundFilm") }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        let layer = AVPlayerLayer(player: context.coordinator.player)
        layer.videoGravity = .resizeAspectFill
        v.layer = layer
        v.wantsLayer = true
        context.coordinator.player.isMuted = true
        return v
    }

    func updateNSView(_ v: NSView, context: Context) {
        let c = context.coordinator
        if c.url != url {
            c.url = url
            c.looper = AVPlayerLooper(player: c.player, templateItem: AVPlayerItem(url: url))
        }
        if playing { c.player.play() } else { c.player.pause() }
    }

    static func dismantleNSView(_ v: NSView, coordinator: Coordinator) { coordinator.player.pause() }
}

/// An embedded web page. Its own data store, nothing kept between talks. A page that doesn't load (no network, a
/// wrong address, a refused certificate) shows its address with a globe, as the preview does, rather than a white
/// page (COMFORT 69); a new address tries again.
struct WebSlide: View {
    let url: URL
    var scale: CGFloat = 1
    @State private var failed: URL?

    var body: some View {
        if failed == url {
            Label(url.absoluteString, systemImage: "globe").font(.system(size: 40 * scale)).foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            WebPage(url: url) { failed = url }
        }
    }
}

struct WebPage: NSViewRepresentable {
    let url: URL
    let failed: @MainActor () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: .zero, configuration: config)
        context.coordinator.failed = failed
        v.navigationDelegate = context.coordinator
        v.load(URLRequest(url: url))
        return v
    }

    func updateNSView(_ v: WKWebView, context: Context) {
        context.coordinator.failed = failed
        if v.url == nil || (v.url != url && !v.isLoading && v.backForwardList.currentItem?.initialURL != url) { v.load(URLRequest(url: url)) }
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var failed: (@MainActor () -> Void)?
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { fail(error) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { fail(error) }
        /// A load the page itself stops (a new address, a link) isn't a failure.
        private func fail(_ error: any Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            failed?()
        }
    }
}
