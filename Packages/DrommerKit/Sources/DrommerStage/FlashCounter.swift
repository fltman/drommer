import Foundation

/// Counts flashes in a sampled picture, as WCAG 2.3.1 defines them: a flash is a pair of opposing changes in relative
/// luminance of 10 % or more where the darker of the two is under 0.80; the general threshold is more than three
/// flashes in any one second over a combined area of a quarter of a 10° field (on a 1024×768 screen 341×256 px, about
/// 2.8 % of the picture). The red threshold counts the same way for saturated red. The stage's tests sample the
/// picture often (60 times a second) on a grid and hand the frames here.
public enum FlashCounter {
    /// A quarter of a 10° field, as a share of the whole picture (WCAG's 341×256 px of 1024×768).
    public static let areaThreshold = (341.0 * 256.0) / (1024.0 * 768.0)

    /// One sample: its time in seconds and one value per grid cell (relative luminance 0…1, or redness for red).
    public struct Frame: Sendable {
        public var time: Double
        public var cells: [Double]
        public init(time: Double, cells: [Double]) { self.time = time; self.cells = cells }
    }

    /// The most flashes in any one second that happen over at least `area` of the picture (an upper bound: each
    /// cell's own worst second, so cells flashing at different moments still count together).
    public static func worstFlashesPerSecond(_ frames: [Frame], area: Double = areaThreshold) -> Double {
        worst(frames, area: area) { transitions($0) }
    }

    /// The same for the red flash threshold: frames of `redness` values, a change of 20 or more counts.
    public static func worstRedFlashesPerSecond(_ frames: [Frame], area: Double = areaThreshold) -> Double {
        worst(frames, area: area) { transitions($0, minimum: 20, darkerBelow: .infinity) }
    }

    /// WCAG's measure for saturated red, from linear R, G, B (0…1): (R − G − B) × 320 where red is saturated
    /// (R / (R + G + B) ≥ 0.8), else 0.
    public static func redness(r: Double, g: Double, b: Double) -> Double {
        let sum = r + g + b
        guard sum > 0, r / sum >= 0.8 else { return 0 }
        return max(0, r - g - b) * 320
    }

    /// Relative luminance from sRGB components 0…1.
    public static func luminance(r: Double, g: Double, b: Double) -> Double {
        0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    public static func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }

    static func worst(_ frames: [Frame], area: Double, _ changes: ([(Double, Double)]) -> [Double]) -> Double {
        guard let n = frames.first?.cells.count, n > 0 else { return 0 }
        var perCell: [Int] = []
        for c in 0..<n {
            perCell.append(mostInOneSecond(changes(frames.map { ($0.time, $0.cells[c]) })))
        }
        return worst(perCell, needed: max(1, Int((area * Double(n)).rounded(.up))))
    }

    /// The count reached by at least `needed` cells, as flashes (a flash is two changes).
    static func worst(_ perCell: [Int], needed: Int) -> Double {
        let sorted = perCell.sorted(by: >)
        return Double(sorted[min(needed, sorted.count) - 1]) / 2
    }

    /// The same count, frame by frame, for a film too long to hold (FLASH-AND-STOP-REVIEW F4): it keeps per cell only
    /// the changes of the last second.
    public struct Stream: Sendable {
        let minimum: Double, darkerBelow: Double, needed: Int
        private var anchor: [Double] = [], direction: [Int8], recent: [[Double]], best: [Int]
        private var started = false
        /// When, first, more than three flashes in a second covered the area (nil: never).
        public private(set) var firstOver: Double?

        public init(cells: Int, area: Double = areaThreshold, minimum: Double = 0.1, darkerBelow: Double = 0.8) {
            self.minimum = minimum
            self.darkerBelow = darkerBelow
            needed = max(1, Int((area * Double(cells)).rounded(.up)))
            direction = Array(repeating: 0, count: cells)
            recent = Array(repeating: [], count: cells)
            best = Array(repeating: 0, count: cells)
        }

        /// For redness values (the red flash threshold).
        public static func red(cells: Int, area: Double = areaThreshold) -> Stream {
            Stream(cells: cells, area: area, minimum: 20, darkerBelow: .infinity)
        }

        public mutating func add(_ f: Frame) {
            guard started else { anchor = f.cells; started = true; return }
            var over = 0
            for c in anchor.indices {
                let v = f.cells[c], d = v - anchor[c]
                if direction[c] != 0, (d > 0) == (direction[c] > 0) {
                    anchor[c] = v
                } else if abs(d) >= minimum, min(v, anchor[c]) < darkerBelow {
                    recent[c].append(f.time)
                    direction[c] = d > 0 ? 1 : -1
                    anchor[c] = v
                }
                if let first = recent[c].first, f.time - first >= 1 { recent[c].removeAll { f.time - $0 >= 1 } }
                best[c] = max(best[c], recent[c].count)
                if recent[c].count > 6 { over += 1 }
            }
            if firstOver == nil, over >= needed { firstOver = f.time }
        }

        public var worstFlashesPerSecond: Double { best.isEmpty ? 0 : FlashCounter.worst(best, needed: needed) }
    }

    /// The times of a cell's changes of `minimum` or more (the darker under `darkerBelow`), each opposite to the one
    /// before: for luminance 0.1 and 0.80.
    static func transitions(_ samples: [(Double, Double)], minimum: Double = 0.1, darkerBelow: Double = 0.8) -> [Double] {
        guard var anchor = samples.first?.1 else { return [] }
        var direction = 0   // +1 rising, −1 falling, 0 not yet
        var out: [Double] = []
        for (t, v) in samples.dropFirst() {
            let d = v - anchor
            if direction != 0, (d > 0) == (direction > 0) {
                anchor = v   // further the same way: the change grows, it isn't a new one
                continue
            }
            if abs(d) >= minimum, min(v, anchor) < darkerBelow {
                out.append(t)
                direction = d > 0 ? 1 : -1
                anchor = v
            }
        }
        return out
    }

    /// The most change times inside any window [t, t + 1).
    static func mostInOneSecond(_ times: [Double]) -> Int {
        var best = 0, start = 0
        for end in times.indices {
            while times[end] - times[start] >= 1 { start += 1 }
            best = max(best, end - start + 1)
        }
        return best
    }
}
