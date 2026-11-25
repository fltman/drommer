import AppKit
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

/// Images decoded once per file.
@MainActor
enum ImageCache {
    private static let cache = NSCache<NSURL, NSImage>()
    static func image(_ url: URL) -> NSImage? {
        if let i = cache.object(forKey: url as NSURL) { return i }
        guard let i = NSImage(contentsOf: url) else { return nil }
        cache.setObject(i, forKey: url as NSURL)
        return i
    }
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

    public init() {
        player.actionAtItemEnd = .pause
    }

    /// Shows this film (nil: none) and plays or pauses it. A new film starts from the beginning.
    public func sync(url: URL?, playing: Bool) {
        if url != self.url {
            self.url = url
            player.replaceCurrentItem(with: url.map { AVPlayerItem(url: $0) })
        }
        if playing, url != nil { player.play() } else { player.pause() }
    }

    public func stop() { sync(url: nil, playing: false) }
}

struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer
    var gravity: AVLayerVideoGravity = .resizeAspect

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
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

/// An embedded web page. Its own data store, nothing kept between talks.
struct WebSlide: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: .zero, configuration: config)
        v.load(URLRequest(url: url))
        return v
    }

    func updateNSView(_ v: WKWebView, context: Context) {
        if v.url == nil || (v.url != url && !v.isLoading && v.backForwardList.currentItem?.initialURL != url) { v.load(URLRequest(url: url)) }
    }
}
