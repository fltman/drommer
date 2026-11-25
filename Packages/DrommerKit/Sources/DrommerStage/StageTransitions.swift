import DrommerCore
import SwiftUI

// presenter-2's entrances (`src/StageTransition.tsx`), as two layers driven by one progress (0 → 1): the scene
// leaving and the scene entering. `direction` is 1 forward, −1 back. Sizes are the stage's own points.

/// The scene leaving.
struct StageExit: ViewModifier, Animatable {
    var effect: TransitionStyle
    var progress: Double
    var direction: Double
    var size: CGSize
    var scale: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = progress
        switch effect {
        case .glide:
            content.scaleEffect(1 - 0.06 * p).offset(x: -direction * 0.24 * size.width * p).opacity(1 - p)
        case .portal:
            content.scaleEffect(1 - 0.06 * p).brightness(-0.45 * p)
        case .prism:
            content.scaleEffect(1 + 0.035 * p).offset(x: -direction * 0.07 * size.width * p).opacity(1 - 0.5 * p)
        case .cinema:
            content.scaleEffect(1 + 0.07 * p).brightness(-0.5 * p)
        default:   // Dream Light
            content.scaleEffect(1 + 0.035 * p).blur(radius: 10 * scale * p).opacity(1 - p)
        }
    }
}

/// The scene entering.
struct StageEntrance: ViewModifier, Animatable {
    var effect: TransitionStyle
    var progress: Double
    var direction: Double
    var size: CGSize
    var scale: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = progress, q = 1 - progress
        switch effect {
        case .glide:
            content.scaleEffect(1 + 0.08 * q).offset(x: direction * 0.65 * size.width * q).opacity(p)
        case .portal:
            // CSS circle(76%): a percentage of the diagonal over √2.
            let radius = 0.76 * (size.width * size.width + size.height * size.height).squareRoot() / 2.squareRoot() * p
            content.scaleEffect(1 + 0.14 * q)
                .mask(Circle().frame(width: 2 * radius, height: 2 * radius).frame(width: size.width, height: size.height))
        case .prism:
            content.offset(x: direction * 0.08 * size.width * q).mask(PrismCut(progress: p, direction: direction))
        case .cinema:
            content.scaleEffect(1 + 0.07 * q)
                .mask(Rectangle().frame(width: size.width, height: size.height * p).frame(width: size.width, height: size.height))
        default:   // Dream Light
            content.scaleEffect(1 + 0.025 * q).blur(radius: 10 * scale * q).opacity(p)
        }
    }
}

/// Prism's diagonal cut: from a sliver at the leading edge, through a slant at 40 %, to the full picture.
struct PrismCut: Shape {
    var progress: Double
    var direction: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in r: CGRect) -> Path {
        // Corner x positions (fractions) for top-left, top-right, bottom-right, bottom-left at 0, 0.4 and 1.
        let forward: [[Double]] = [[0, 0, 0, 0], [0, 0.75, 0.45, 0], [0, 1, 1, 0]]
        let back: [[Double]] = [[1, 1, 1, 1], [0.55, 1, 1, 0.25], [0, 1, 1, 0]]
        let k = direction > 0 ? forward : back
        let (a, b, t) = progress < 0.4 ? (k[0], k[1], progress / 0.4) : (k[1], k[2], (progress - 0.4) / 0.6)
        let x = (0..<4).map { (a[$0] + (b[$0] - a[$0]) * t) * r.width }
        var path = Path()
        path.move(to: CGPoint(x: x[0], y: 0))
        path.addLine(to: CGPoint(x: x[1], y: 0))
        path.addLine(to: CGPoint(x: x[2], y: r.height))
        path.addLine(to: CGPoint(x: x[3], y: r.height))
        path.closeSubpath()
        return path
    }
}

/// Prism's sweep of light across the cut.
struct PrismLight: View, Animatable {
    var progress: Double
    var direction: Double
    var size: CGSize

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let p = progress
        let opacity = p < 0.25 ? 0.6 * p / 0.25 : 0.6 * (1 - (p - 0.25) / 0.75)
        LinearGradient(colors: [.clear, .white.opacity(0.9), Color(red: 0.6, green: 0.8, blue: 1).opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: size.width * 0.35, height: size.height * 1.4)
            .rotationEffect(.degrees(-20))
            .offset(x: (direction * (2 * p - 1)) * 1.1 * size.width)
            .opacity(opacity)
            .blendMode(.screen)
            .frame(width: size.width, height: size.height)
    }
}
