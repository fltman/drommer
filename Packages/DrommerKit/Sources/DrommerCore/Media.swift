import Foundation

/// What a slide shows (presenter-2 `StageMedia`). Images and films point at a `MediaAsset` of the talk by id.
public enum Media: Equatable, Sendable {
    case image(asset: String)
    case video(asset: String, autoplay: Bool, startLabel: String)
    case web(url: String)
    case link(url: String)
    case terminal(prompt: String, showThinking: Bool, autoAdvance: Bool)
    case poll(question: String, options: [String])

    public enum Kind: String, CaseIterable, Sendable { case image, video, web, link, terminal, poll }

    public var kind: Kind {
        switch self {
        case .image: .image
        case .video: .video
        case .web: .web
        case .link: .link
        case .terminal: .terminal
        case .poll: .poll
        }
    }

    /// The asset an image or film uses.
    public var assetID: String? {
        switch self {
        case .image(let a), .video(let a, _, _): a
        default: nil
        }
    }

    /// presenter-2's limits for a poll: a question of at most 180 characters, 2–6 different options of at most 80.
    public static let pollQuestionLimit = 180
    public static let pollOptionLimit = 80
    public static let pollOptions = 2...6
}

extension Media: Codable {
    enum CodingKeys: String, CodingKey { case kind, asset, autoplay, startLabel, url, prompt, showThinking, autoAdvance, question, options }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try c.decode(String.self, forKey: .kind)
        guard let kind = Kind(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "Unknown media kind \(raw).")
        }
        switch kind {
        case .image: self = .image(asset: try c.decode(String.self, forKey: .asset))
        case .video:
            self = .video(asset: try c.decode(String.self, forKey: .asset),
                          autoplay: try c.decode(Bool.self, forKey: .autoplay, default: true),
                          startLabel: try c.decode(String.self, forKey: .startLabel, default: ""))
        case .web: self = .web(url: try c.decode(String.self, forKey: .url))
        case .link: self = .link(url: try c.decode(String.self, forKey: .url))
        case .terminal:
            self = .terminal(prompt: try c.decode(String.self, forKey: .prompt, default: ""),
                             showThinking: try c.decode(Bool.self, forKey: .showThinking, default: true),
                             autoAdvance: try c.decode(Bool.self, forKey: .autoAdvance, default: true))
        case .poll:
            self = .poll(question: try c.decode(String.self, forKey: .question), options: try c.decode([String].self, forKey: .options))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind.rawValue, forKey: .kind)
        switch self {
        case .image(let asset): try c.encode(asset, forKey: .asset)
        case .video(let asset, let autoplay, let startLabel):
            try c.encode(asset, forKey: .asset)
            try c.encode(autoplay, forKey: .autoplay)
            try c.encode(startLabel, forKey: .startLabel)
        case .web(let url), .link(let url): try c.encode(url, forKey: .url)
        case .terminal(let prompt, let showThinking, let autoAdvance):
            try c.encode(prompt, forKey: .prompt)
            try c.encode(showThinking, forKey: .showThinking)
            try c.encode(autoAdvance, forKey: .autoAdvance)
        case .poll(let question, let options):
            try c.encode(question, forKey: .question)
            try c.encode(options, forKey: .options)
        }
    }
}

/// An image or film the talk owns. The bytes live in the package's `media/` folder under `file`.
public struct MediaAsset: Codable, Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case image, video }

    public var id: String
    public var kind: Kind
    /// The name it was added with, for people.
    public var name: String
    /// The file name inside `media/`.
    public var file: String
    public var bytes: Int64
    /// SHA-256 of the bytes, hex, so the same file added twice is stored once.
    public var sha256: String
    /// A film's captions, once transcribed (nil: none yet).
    public var captions: CaptionSet?
    /// Made by a paid service (Generate Image): kept in the talk even when no slide uses it any more, so undo never
    /// loses paid work (COMFORT 59).
    public var paid: Bool?
    /// What a paid vision call said the picture shows, kept with the picture even when the slide's description is
    /// undone or changed.
    public var aiDescription: String?

    public init(id: String, kind: Kind, name: String, file: String, bytes: Int64, sha256: String) {
        self.id = id
        self.kind = kind
        self.name = name
        self.file = file
        self.bytes = bytes
        self.sha256 = sha256
    }

    /// Image and film types a talk takes, by file extension, and the kind each is.
    public static let extensions: [String: Kind] = [
        "png": .image, "jpg": .image, "jpeg": .image, "heic": .image, "gif": .image, "webp": .image, "tiff": .image,
        "mp4": .video, "mov": .video, "m4v": .video,
    ]

    /// The kind of a file, from its first bytes (never from its name alone: a name can lie).
    public static func sniff(_ data: Data) -> (kind: Kind, ext: String)? {
        let b = [UInt8](data.prefix(16))
        func has(_ sig: [UInt8], at offset: Int = 0) -> Bool {
            b.count >= offset + sig.count && Array(b[offset..<(offset + sig.count)]) == sig
        }
        if has([0x89, 0x50, 0x4E, 0x47]) { return (.image, "png") }
        if has([0xFF, 0xD8, 0xFF]) { return (.image, "jpg") }
        if has([0x47, 0x49, 0x46, 0x38]) { return (.image, "gif") }
        if has([0x52, 0x49, 0x46, 0x46]), has([0x57, 0x45, 0x42, 0x50], at: 8) { return (.image, "webp") }
        if has([0x49, 0x49, 0x2A, 0x00]) || has([0x4D, 0x4D, 0x00, 0x2A]) { return (.image, "tiff") }
        if has([0x66, 0x74, 0x79, 0x70], at: 4) {
            let brand = String(decoding: b.count >= 12 ? b[8..<12] : [], as: UTF8.self)
            if ["heic", "heix", "mif1", "msf1", "heim", "heis"].contains(brand) { return (.image, "heic") }
            if brand == "qt  " { return (.video, "mov") }
            return (.video, brand.hasPrefix("M4V") ? "m4v" : "mp4")
        }
        return nil
    }
}
