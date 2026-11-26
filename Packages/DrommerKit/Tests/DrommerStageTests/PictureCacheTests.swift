import Foundation
import Testing
@testable import DrommerStage

/// The stage's pictures under a cost limit, the coming ones kept (the 250-slide run's memory point:
/// 419 MB while presenting, 332 MB after, with no limit and nothing emptied at Stop).
@Suite struct PictureCacheTests {
    func url(_ i: Int) -> URL { URL(fileURLWithPath: "/stage/\(i).jpg") }

    @Test func theLeastRecentlyUsedGoFirstUnderTheLimit() {
        var c = PictureCache<Int>(costLimit: 300)
        for i in 0..<3 { c.insert(i, for: url(i), cost: 100) }
        _ = c.value(url(0))                     // 0 used again: 1 is now the oldest
        c.insert(3, for: url(3), cost: 100)
        #expect(c.cost == 300 && c.count == 3)
        #expect(c.contains(url(0)) && !c.contains(url(1)) && c.contains(url(2)) && c.contains(url(3)))
    }

    @Test func theComingPicturesAreKeptWhateverTheyCost() {
        var c = PictureCache<Int>(costLimit: 200)
        c.keep([url(0), url(1)])                // this step and the next: kept even over the limit
        c.insert(0, for: url(0), cost: 150)
        c.insert(1, for: url(1), cost: 150)
        #expect(c.cost == 300)
        c.insert(2, for: url(2), cost: 150)     // an older step's: goes as soon as it's over
        #expect(c.contains(url(0)) && c.contains(url(1)) && !c.contains(url(2)))
        c.keep([url(1)])                        // moved on: 0 may go now
        #expect(!c.contains(url(0)) && c.contains(url(1)) && c.cost == 150)
    }

    @Test func stopEmptiesIt() {
        var c = PictureCache<Int>(costLimit: 1000)
        for i in 0..<5 { c.insert(i, for: url(i), cost: 100) }
        c.keep([url(4)])
        c.removeAll()
        #expect(c.count == 0 && c.cost == 0)
        c.insert(9, for: url(9), cost: 2000)    // nothing kept any more: over the limit, it goes at once
        #expect(c.count == 0)
    }

    @MainActor @Test func stopPresentingLetsTheStagesPicturesGo() async throws {
        let picture = try PicturesAheadTests.jpeg(1600, 900)
        defer { try? FileManager.default.removeItem(at: picture) }
        for t in StagePictures.prefetch([picture]) { await t.value }
        #expect(ImageCache.cached(picture) && ImageCache.cachedBytes > 0)
        StagePictures.empty()
        #expect(!ImageCache.cached(picture) && ImageCache.cachedBytes == 0)
    }
}
