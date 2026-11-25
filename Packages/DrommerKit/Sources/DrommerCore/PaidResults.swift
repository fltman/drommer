import Foundation

/// Paid work the document keeps whatever undo does (COMFORT 59, as Flimmer keeps the Dramaturg's results): undo takes a
/// generated picture off its slide, or a description out of the slide's notes, but not out of the talk. Undo restores
/// whole earlier talks, so the document puts these back after every change (`Talk.keeping`).
public struct PaidResults: Equatable, Sendable {
    public private(set) var assets: [String: MediaAsset] = [:]
    public private(set) var descriptions: [String: String] = [:]

    public init() {}

    public mutating func keep(_ asset: MediaAsset) {
        var a = asset
        a.paid = true
        assets[a.id] = a
    }

    public mutating func keep(description: String, for assetID: String) { descriptions[assetID] = description }

    /// A translation the paid text service sent (FLASH-AND-STOP-REVIEW S2), with the slide text it was made from. It
    /// isn't put into the talk by itself (a Stop after it came means it isn't applied); asking for the same translation
    /// of the same text again uses it instead of a new paid request, and so does Translate after an undo.
    public struct KeptTranslation: Equatable, Sendable {
        public var slide: UUID
        public var language: String
        public var source: SlideContent
        public var translation: SlideTranslation
    }
    public private(set) var translations: [KeptTranslation] = []

    public mutating func keep(_ translation: SlideTranslation, of source: SlideContent, slide: UUID, language: String) {
        translations.removeAll { $0.slide == slide && $0.language == language }
        translations.append(KeptTranslation(slide: slide, language: language, source: source, translation: translation))
    }

    /// The kept translation of exactly this text, if there is one (text changed since: none).
    public func translation(of source: SlideContent, slide: UUID, language: String) -> SlideTranslation? {
        translations.first { $0.slide == slide && $0.language == language && $0.source == source }?.translation
    }

    /// Nothing to put back into a talk (kept translations are never put back by themselves).
    public var isEmpty: Bool { assets.isEmpty && descriptions.isEmpty }

    /// The person removed these (Remove Unused…): no longer kept.
    public mutating func forget(_ ids: [String]) {
        for id in ids { assets[id] = nil; descriptions[id] = nil }
    }

    /// Picks up what an opened talk already keeps (paid assets and their descriptions), so undo after reopening keeps it too.
    public init(from talk: Talk) {
        for a in talk.assets {
            if a.paid == true { assets[a.id] = a }
            if let d = a.aiDescription { descriptions[a.id] = d }
        }
    }
}

extension Talk {
    /// Every asset a slide or subslide uses (media and background films).
    public var usedAssetIDs: Set<String> { Set(slides.flatMap(\.assetIDs)) }

    /// Generated pictures no slide uses: what Remove Unused… would take out.
    public var unusedPaidAssets: [MediaAsset] {
        let used = usedAssetIDs
        return assets.filter { $0.paid == true && !used.contains($0.id) }
    }

    /// This talk with every kept paid result in it: missing paid assets added back (no slide changes), descriptions
    /// kept on their pictures.
    public func keeping(_ kept: PaidResults) -> Talk {
        guard !kept.isEmpty else { return self }
        var t = self
        for (id, asset) in kept.assets.sorted(by: { $0.key < $1.key }) {
            if let i = t.assets.firstIndex(where: { $0.id == id }) {
                t.assets[i].paid = true
            } else {
                t.assets.append(asset)
            }
        }
        for (id, text) in kept.descriptions {
            if let i = t.assets.firstIndex(where: { $0.id == id }) { t.assets[i].aiDescription = text }
        }
        return t
    }
}
