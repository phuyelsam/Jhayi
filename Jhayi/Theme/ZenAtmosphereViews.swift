import SwiftUI

/// Constant compile-time RGB palettes for the stage visual auras (zero runtime hex parsing!).
private enum AuraPalettes {
    static let foundation = (
        Color(.sRGB, red: 0.455, green: 0.820, blue: 0.910, opacity: 1),
        Color(.sRGB, red: 0.561, green: 0.878, blue: 0.682, opacity: 1),
        Color(.sRGB, red: 0.976, green: 0.855, blue: 0.537, opacity: 1)
    )
    static let access = (
        Color(.sRGB, red: 0.961, green: 0.800, blue: 0.478, opacity: 1),
        Color(.sRGB, red: 0.910, green: 0.659, blue: 0.420, opacity: 1),
        Color(.sRGB, red: 1.000, green: 0.953, blue: 0.820, opacity: 1)
    )
    static let firstJhana = (
        Color(.sRGB, red: 0.969, green: 0.765, blue: 0.282, opacity: 1),
        Color(.sRGB, red: 0.961, green: 0.608, blue: 0.259, opacity: 1),
        Color(.sRGB, red: 1.000, green: 0.937, blue: 0.659, opacity: 1)
    )
    static let secondJhana = (
        Color(.sRGB, red: 0.329, green: 0.769, blue: 0.910, opacity: 1),
        Color(.sRGB, red: 0.490, green: 0.886, blue: 0.878, opacity: 1),
        Color(.sRGB, red: 0.839, green: 0.980, blue: 1.000, opacity: 1)
    )
    static let thirdJhana = (
        Color(.sRGB, red: 0.302, green: 0.733, blue: 0.639, opacity: 1),
        Color(.sRGB, red: 0.478, green: 0.851, blue: 0.776, opacity: 1),
        Color(.sRGB, red: 0.737, green: 0.933, blue: 0.894, opacity: 1)
    )
    static let fourthJhana = (
        Color.white,
        Color(.sRGB, red: 0.937, green: 0.914, blue: 1.000, opacity: 1),
        Color(.sRGB, red: 1.000, green: 0.965, blue: 0.839, opacity: 1)
    )

    static let springRipple = Color(.sRGB, red: 0.737, green: 0.937, blue: 1.0, opacity: 1)
    static let pitiMote = Color(.sRGB, red: 1.0, green: 0.902, blue: 0.580, opacity: 1)
    static let petalBlue = Color(.sRGB, red: 0.659, green: 0.784, blue: 0.973, opacity: 1)
    static let petalPink = Color(.sRGB, red: 0.973, green: 0.753, blue: 0.812, opacity: 1)
    static let petalAqua = Color(.sRGB, red: 0.737, green: 0.937, blue: 0.969, opacity: 1)
    static let petalMint = Color(.sRGB, red: 0.608, green: 0.878, blue: 0.722, opacity: 1)
    static let petalRose = Color(.sRGB, red: 0.965, green: 0.722, blue: 0.741, opacity: 1)
    static let petalLeaf = Color(.sRGB, red: 0.537, green: 0.812, blue: 0.471, opacity: 1)
}

/// Calm 30 fps GPU-accelerated Jhāna-stage visual aura behind Zenny.
/// Automatically pauses on Reduce Motion, app inactivity, or Night Blackout.
struct BreathAuroraView: View {
    var breathIntensity: Double
    var isHolding: Bool
    var stage: JhanaStageVisual = .foundation
    var isDeepSitMode: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startDate = Date()

    private var isPaused: Bool {
        reduceMotion || scenePhase != .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isPaused)) { context in
            let t = isPaused ? 0.0 : context.date.timeIntervalSince(startDate)
            let intensity = max(0.0, min(1.0, breathIntensity))
            let holdBoost = isHolding ? 1.0 : 0.0
            let dimFactor = isDeepSitMode ? 0.52 : 1.0

            Canvas { ctx, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let minDim = min(size.width, size.height)
                let baseRadius = minDim * (0.30 + 0.12 * intensity + 0.03 * holdBoost)

                let palette: (Color, Color, Color) = {
                    switch stage {
                    case .foundation: return AuraPalettes.foundation
                    case .access: return AuraPalettes.access
                    case .firstJhana: return AuraPalettes.firstJhana
                    case .secondJhana: return AuraPalettes.secondJhana
                    case .thirdJhana: return AuraPalettes.thirdJhana
                    case .fourthJhana: return AuraPalettes.fourthJhana
                    }
                }()

                let lobes: [(Color, Double, Double, Double)] = [
                    (palette.0, 0.52, 0.0, 0.11),
                    (palette.1, -0.38, 2.09, 0.10),
                    (palette.2, 0.28, 4.18, 0.08)
                ]

                for (idx, cfg) in lobes.enumerated() {
                    let speedScale = stage == .fourthJhana ? 0.35 : (stage == .thirdJhana ? 0.55 : 1.0)
                    let angle = t * cfg.1 * speedScale + cfg.2
                    let orbit = baseRadius * cfg.3 * (0.65 + 0.45 * intensity)
                    let lobeCenter = CGPoint(
                        x: center.x + cos(angle) * orbit,
                        y: center.y + sin(angle) * orbit
                    )
                    let lobeRadius = baseRadius * (1.06 + 0.07 * sin(t * 0.95 + Double(idx) * 2.1))
                    let opacity = (idx == 2 ? (0.24 + 0.18 * intensity + 0.18 * holdBoost) : (0.34 + 0.16 * intensity)) * dimFactor

                    let grad = Gradient(stops: [
                        .init(color: cfg.0.opacity(opacity), location: 0.0),
                        .init(color: cfg.0.opacity(opacity * 0.52), location: 0.55),
                        .init(color: cfg.0.opacity(0.0), location: 1.0)
                    ])
                    let rect = CGRect(
                        x: lobeCenter.x - lobeRadius,
                        y: lobeCenter.y - lobeRadius,
                        width: lobeRadius * 2,
                        height: lobeRadius * 2
                    )
                    ctx.fill(
                        Path(ellipseIn: rect),
                        with: .radialGradient(grad, center: lobeCenter, startRadius: 4, endRadius: lobeRadius)
                    )
                }

                guard !reduceMotion else { return }

                switch stage {
                case .secondJhana:
                    for i in 0..<4 {
                        let progress = (t * 0.24 + Double(i) * 0.25).truncatingRemainder(dividingBy: 1.0)
                        let r = minDim * (0.14 + 0.34 * progress)
                        let alpha = (1.0 - progress) * 0.42 * dimFactor
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(AuraPalettes.springRipple.opacity(alpha)), lineWidth: 2.0)
                    }
                case .firstJhana, .access:
                    for i in 0..<12 {
                        let seed = Double(i) * 1.618
                        let phase = (t * 0.22 + seed).truncatingRemainder(dividingBy: 1.0)
                        let theta = seed * 6.283 + t * 0.15
                        let r = baseRadius * (0.25 + 0.85 * phase)
                        let x = center.x + cos(theta) * r
                        let y = center.y + sin(theta) * r
                        let alpha = sin(phase * .pi) * 0.60 * dimFactor
                        let sz = 3.0 + 3.0 * sin(phase * .pi)
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x - sz / 2, y: y - sz / 2, width: sz, height: sz)),
                            with: .color(AuraPalettes.pitiMote.opacity(alpha))
                        )
                    }
                case .fourthJhana:
                    for i in 0..<3 {
                        let r = baseRadius * (0.78 + Double(i) * 0.14)
                        let alpha = (0.34 - Double(i) * 0.09) * dimFactor
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                            with: .color(Color.white.opacity(alpha)),
                            lineWidth: 1.5
                        )
                    }
                default:
                    // Behind Zenny in a dark sit the ring reads as a stray outline.
                    if isDeepSitMode { break }
                    var ripplePath = Path()
                    let segments = 64
                    let ringBase = baseRadius * 0.94
                    for i in 0...segments {
                        let theta = (Double(i) / Double(segments)) * 2.0 * .pi
                        let wobble =
                            sin(theta * 3.0 + t * 0.85) * (3.5 + 2.5 * intensity) +
                            cos(theta * 5.0 - t * 0.6) * 2.0
                        let r = ringBase + wobble
                        let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
                        if i == 0 { ripplePath.move(to: pt) } else { ripplePath.addLine(to: pt) }
                    }
                    ripplePath.closeSubpath()
                    ctx.stroke(
                        ripplePath,
                        with: .color(Color.white.opacity((0.42 + 0.22 * holdBoost) * dimFactor)),
                        lineWidth: isHolding ? 3.0 : 1.8
                    )
                }
            }
            .drawingGroup()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Calm 30 fps drifting lotus petals and sunlight motes (pauses when Reduce Motion or inactive).
struct DriftingPetalsCanvas: View {
    var petalCount: Int = 8
    var speedMultiplier: Double = 1.0
    var stage: JhanaStageVisual = .foundation

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startDate = Date()

    private var isPaused: Bool {
        reduceMotion || scenePhase != .active
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isPaused)) { context in
            let t = isPaused ? 0.0 : context.date.timeIntervalSince(startDate) * speedMultiplier
            Canvas { ctx, size in
                for idx in 0..<petalCount {
                    let seed = Double(idx) * 1.6180339
                    let orbitSpeed = (stage == .fourthJhana ? 0.10 : 0.18) + Double(idx % 4) * 0.04
                    let angle = t * orbitSpeed + seed * 4.0
                    let radiusX = size.width * (0.32 + Double(idx % 3) * 0.065)
                    let radiusY = size.height * (0.29 + Double((idx + 1) % 3) * 0.06)

                    let x = size.width * 0.5 + cos(angle) * radiusX
                    let y = size.height * 0.5 + sin(angle * 0.85 + seed) * radiusY

                    let isPetal = idx % 3 != 0
                    let pulse = 0.55 + 0.45 * sin(t * 1.3 + seed * 3.0)

                    var layerCtx = ctx
                    layerCtx.translateBy(x: x, y: y)
                    layerCtx.rotate(by: .radians(angle * 1.2 + seed))
                    layerCtx.opacity = isPetal ? (0.42 + 0.30 * pulse) : (0.32 + 0.40 * pulse)

                    if isPetal {
                        let petalRect = CGRect(x: -6.5, y: -3.2, width: 13, height: 6.4)
                        let petalColor: Color = {
                            switch stage {
                            case .thirdJhana:
                                return idx.isMultiple(of: 2) ? AuraPalettes.petalBlue : AuraPalettes.petalPink
                            case .fourthJhana:
                                return Color.white.opacity(0.85)
                            case .secondJhana:
                                return idx.isMultiple(of: 2) ? AuraPalettes.petalAqua : AuraPalettes.petalMint
                            default:
                                return idx.isMultiple(of: 2) ? AuraPalettes.petalRose : AuraPalettes.petalLeaf
                            }
                        }()
                        layerCtx.fill(Path(ellipseIn: petalRect), with: .color(petalColor))
                    } else {
                        let moteRect = CGRect(x: -2.5, y: -2.5, width: 5, height: 5)
                        layerCtx.fill(Path(ellipseIn: moteRect), with: .color(stage == .fourthJhana ? .white : ZenTheme.lotusGold))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
