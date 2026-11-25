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
        guard let n = frames.first?.cells.count, n > 0 else { return 0 }
        var perCell: [Int] = []
        for c in 0..<n {
            let changes = transitions(frames.map { ($0.time, $0.cells[c]) })
            perCell.append(mostInOneSecond(changes))
        }
        let needed = max(1, Int((area * Double(n)).rounded(.up)))
        let sorted = perCell.sorted(by: >)
        return Double(sorted[min(needed, sorted.count) - 1]) / 2
    }

    /// The times of a cell's changes of 10 % or more (darker under 0.80), each opposite to the one before.
    static func transitions(_ samples: [(Double, Double)]) -> [Double] {
        guard var anchor = samples.first?.1 else { return [] }
        var direction = 0   // +1 rising, −1 falling, 0 not yet
        var out: [Double] = []
        for (t, v) in samples.dropFirst() {
            let d = v - anchor
            if direction != 0, (d > 0) == (direction > 0) {
                anchor = v   // further the same way: the change grows, it isn't a new one
                continue
            }
            if abs(d) >= 0.1, min(v, anchor) < 0.8 {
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
