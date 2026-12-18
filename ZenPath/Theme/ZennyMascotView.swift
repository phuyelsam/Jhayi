import SwiftUI

enum ZennyMood: Sendable {
    case idle
    case meditating
    case celebrating
    case portrait
    case sleepy
}

/// Layered Zenny mascot view capped at 30 fps, pausing automatically when inactive
/// or when Reduce Motion is enabled. Purely decorative (hidden from VoiceOver).
struct ZennyMascotView: View {
    var mood: ZennyMood = .idle
    var breathScale: CGFloat = 1.0
    var size: CGFloat = 140
    var showCloud: Bool = false
    var stage: JhanaStageVisual = .foundation

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startDate = Date()

    private var shouldPauseAnimation: Bool {
        reduceMotion || scenePhase != .active
    }

    var body: some View {
        Group {
            switch mood {
            case .portrait:
                portraitMedallion
            case .meditating:
                articulatedMeditatingRig
            case .idle:
                articulatedIdleRig
            case .celebrating:
                articulatedCelebratingRig
            case .sleepy:
                articulatedSleepyRig
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - 1. 30 fps Articulated Meditating Rig

    private var articulatedMeditatingRig: some View {
        let frameSide = size * (showCloud ? 1.38 : 1.18)

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: shouldPauseAnimation)) { context in
            let t = shouldPauseAnimation ? 0.0 : context.date.timeIntervalSince(startDate)
            let breathNorm = max(0.0, min(1.0, Double(breathScale - 0.88) / 0.36))

            let freq = stage == .fourthJhana ? 0.95 : (stage == .thirdJhana ? 1.2 : 1.55)
            let bodyLift = shouldPauseAnimation ? 0.0 : (sin(t * freq) * (stage == .fourthJhana ? 3.0 : 5.0) - CGFloat(breathNorm * 4.0))
            let cloudBob = shouldPauseAnimation ? 0.0 : sin(t * freq - 0.75) * 3.2
            let cloudPuffX = shouldPauseAnimation ? 1.0 : (1.0 + 0.022 * cos(t * freq - 0.75))
            let cloudPuffY = shouldPauseAnimation ? 1.0 : (1.0 - 0.018 * cos(t * freq - 0.75))

            let breatheX = shouldPauseAnimation ? 1.0 : (0.97 + CGFloat(breathNorm * 0.05) + CGFloat(sin(t * freq) * 0.008))
            let breatheY = shouldPauseAnimation ? 1.0 : (0.98 + CGFloat(breathNorm * 0.04) - CGFloat(sin(t * freq) * 0.006))
            let headBodyTilt = shouldPauseAnimation ? 0.0 : (sin(t * 0.85) * (stage == .fourthJhana ? 0.5 : 1.2))
            let sproutSway = shouldPauseAnimation ? 0.0 : (sin(t * 1.8 - 1.1) * (stage == .fourthJhana ? 2.0 : 4.5) + Double(breathNorm * 2.0))

            ZStack {
                if showCloud && !reduceMotion {
                    DriftingPetalsCanvas(petalCount: 8, speedMultiplier: 0.75, stage: stage)
                        .frame(width: size * 1.65, height: size * 1.45)
                }

                Image("ZennyMedCloud")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: frameSide, height: frameSide)
                    .scaleEffect(x: cloudPuffX, y: cloudPuffY, anchor: UnitPoint(x: 0.5, y: 0.78))
                    .offset(y: cloudBob)
                    .shadow(color: Color.black.opacity(0.12), radius: 8, y: 5)

                Image("ZennyMedBody")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: frameSide, height: frameSide)
                    .scaleEffect(x: breatheX, y: breatheY, anchor: UnitPoint(x: 0.5, y: 0.62))
                    .rotationEffect(.degrees(headBodyTilt), anchor: UnitPoint(x: 0.5, y: 0.65))
                    .offset(y: bodyLift)
                    .shadow(color: Color.black.opacity(0.10), radius: 5, y: 3)

                Image("ZennyMedSprout")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: frameSide, height: frameSide)
                    .scaleEffect(x: breatheX, y: breatheY, anchor: UnitPoint(x: 0.5, y: 0.62))
                    .rotationEffect(.degrees(sproutSway), anchor: UnitPoint(x: 0.5, y: 0.164))
                    .rotationEffect(.degrees(headBodyTilt), anchor: UnitPoint(x: 0.5, y: 0.65))
                    .offset(y: bodyLift)
            }
            .frame(
                width: showCloud ? size * 1.55 : size * 1.18,
                height: showCloud ? size * 1.42 : size * 1.18
            )
        }
    }

    // MARK: - 2. 30 fps Idle Rig

    private var articulatedIdleRig: some View {
        let frameSide = size * 1.15

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: shouldPauseAnimation)) { context in
            let t = shouldPauseAnimation ? 0.0 : context.date.timeIntervalSince(startDate)
            let floatY = shouldPauseAnimation ? 0.0 : sin(t * 2.0) * 2.8
            let tilt = shouldPauseAnimation ? 0.0 : sin(t * 1.1) * 1.2
            let scaleX = shouldPauseAnimation ? 1.0 : (1.0 + 0.015 * sin(t * 2.0))
            let scaleY = shouldPauseAnimation ? 1.0 : (1.0 - 0.012 * sin(t * 2.0))

            let blinkCycle = t.truncatingRemainder(dividingBy: 4.2)
            let isBlinking = !shouldPauseAnimation && blinkCycle > 3.92 && blinkCycle < 4.10

            ZStack {
                Image("ZennyIdle")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: frameSide, height: frameSide)

                if isBlinking {
                    closedEyelidOverlay(frameSide: frameSide)
                        .position(x: frameSide * 0.422, y: frameSide * 0.385)
                    closedEyelidOverlay(frameSide: frameSide)
                        .position(x: frameSide * 0.578, y: frameSide * 0.385)
                }
            }
            .frame(width: frameSide, height: frameSide)
            .scaleEffect(x: scaleX, y: scaleY, anchor: .bottom)
            .rotationEffect(.degrees(tilt), anchor: .bottom)
            .offset(y: floatY)
            .shadow(color: Color.black.opacity(0.12), radius: 5, y: 3)
        }
        .frame(width: size * 1.18, height: size * 1.18)
    }

    private func closedEyelidOverlay(frameSide: CGFloat) -> some View {
        let eyeD = frameSide * 0.068
        let furColor = Color(.sRGB, red: 0.537, green: 0.416, blue: 0.314, opacity: 1.0)
        let lineColor = Color(.sRGB, red: 0.290, green: 0.192, blue: 0.133, opacity: 1.0)
        return ZStack {
            Circle()
                .fill(furColor)
                .frame(width: eyeD, height: eyeD)
            Path { p in
                p.move(to: CGPoint(x: 2, y: eyeD * 0.52))
                p.addQuadCurve(
                    to: CGPoint(x: eyeD - 2, y: eyeD * 0.52),
                    control: CGPoint(x: eyeD * 0.5, y: eyeD * 0.85)
                )
            }
            .stroke(lineColor, style: StrokeStyle(lineWidth: max(1.6, frameSide * 0.015), lineCap: .round))
            .frame(width: eyeD, height: eyeD)
        }
    }

    // MARK: - 3. Gentle Quiet Milestone Rig (Calm, Never Manic)

    private var articulatedCelebratingRig: some View {
        let frameSide = size * 1.18

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: shouldPauseAnimation)) { context in
            let t = shouldPauseAnimation ? 0.0 : context.date.timeIntervalSince(startDate)
            let gentleLift = shouldPauseAnimation ? 0.0 : sin(t * 1.8) * -3.5
            let glowScale = shouldPauseAnimation ? 1.0 : (1.0 + 0.06 * sin(t * 1.8))

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [ZenTheme.lotusGold.opacity(0.32), .clear],
                            center: .center,
                            startRadius: 8,
                            endRadius: size * 0.65
                        )
                    )
                    .frame(width: size * 1.24, height: size * 1.24)
                    .scaleEffect(glowScale)

                Image("ZennyCelebrating")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: frameSide, height: frameSide)
                    .offset(y: gentleLift)
                    .shadow(color: Color.black.opacity(0.12), radius: 6, y: 4)
            }
        }
        .frame(width: size * 1.24, height: size * 1.24)
    }

    // MARK: - 4. Cozy Sleepy Breathing Rig

    private var articulatedSleepyRig: some View {
        let frameSide = size * 1.15

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: shouldPauseAnimation)) { context in
            let t = shouldPauseAnimation ? 0.0 : context.date.timeIntervalSince(startDate)
            let breathe = shouldPauseAnimation ? 0.0 : sin(t * 1.2)
            let scaleY = 1.0 + 0.028 * breathe
            let scaleX = 1.0 - 0.015 * breathe

            Image("ZennySleepy")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: frameSide, height: frameSide)
                .scaleEffect(x: scaleX, y: scaleY, anchor: .bottom)
                .shadow(color: Color.black.opacity(0.10), radius: 5, y: 3)
        }
        .frame(width: size * 1.18, height: size * 1.18)
    }

    // MARK: - 5. Circular Portrait Medallion

    private var portraitMedallion: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [ZenTheme.cardBg, ZenTheme.subtleSurface],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.6
                    )
                )

            Image("ZennyIdle")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: size * 1.18, height: size * 1.18)
                .offset(y: size * 0.12)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(ZenTheme.cardBorder, lineWidth: max(1.5, size * 0.04))
        )
        .shadow(color: ZenTheme.cardShadow.opacity(0.35), radius: 2, y: 1.5)
    }
}
