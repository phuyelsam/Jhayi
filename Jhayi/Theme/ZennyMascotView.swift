import SwiftUI

/// Zenny, animated by `ZennyMotion` and drawn by `ZennyArtist`.
///
/// Pauses when the app is inactive, holds a still pose when Reduce Motion is on, and is hidden from VoiceOver
/// because he is decorative.
struct ZennyMascotView: View {
    var mood: ZennyMood = .idle
    var size: CGFloat = 140
    var showCloud: Bool = false
    var stage: JhanaStageVisual = .foundation
    /// A breath for Zenny to follow exactly. `nil` lets him breathe on his own.
    var breath: ZennyBreath?
    /// Overrides whether his eyes are open. `nil` follows the mood.
    var eyesOpen: Bool?
    /// Follows a finger, giggles when tapped and leans into a stroke. Leave off inside buttons.
    var isInteractive: Bool = false
    var greetsOnAppear: Bool = false
    var bowsOnAppear: Bool = false
    /// Zenny glances down whenever this changes.
    var glanceTrigger: Int = 0
    /// Zenny lets out one long soft breath whenever this changes.
    var sighTrigger: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var motion = ZennyMotion()
    @State private var touch: CGPoint?
    @State private var tapCount = 0
    /// Counts the moments that deserve full smoothness. Resting takes half the frames, which spares the battery.
    @State private var livelyMoments = 0
    @State private var isLively = false

    /// Room around the drawing for raised arms, hops and sparks, which may spill past the layout frame.
    private static let bleed: CGFloat = 130

    private var frameSize: CGSize {
        showCloud ? CGSize(width: size * 1.55, height: size * 1.42) : CGSize(width: size * 1.18, height: size * 1.18)
    }

    private var scale: CGFloat { size * (showCloud ? 1.3 : 1.15) / ZennyArtist.side }

    /// Where the drawing's own origin sits in the layout frame.
    private var artOrigin: CGPoint {
        let side = ZennyArtist.side * scale
        return CGPoint(x: (frameSize.width - side) / 2, y: (frameSize.height - side) / 2)
    }

    var body: some View {
        Group {
            if mood == .portrait {
                portraitMedallion
            } else if isInteractive {
                figure
                    .contentShape(Rectangle())
                    .gesture(touchGesture)
                    .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: tapCount)
            } else {
                figure
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Living Figure

    private var figure: some View {
        TimelineView(.animation(
            minimumInterval: isLively ? 1.0 / 60.0 : 1.0 / 30.0,
            paused: reduceMotion || scenePhase != .active
        )) { context in
            let pose = reduceMotion
                ? ZennyMotion.stillPose(for: input)
                : motion.pose(at: context.date.timeIntervalSinceReferenceDate, input: input)
            ZStack {
                if mood == .celebrating { milestoneGlow(lungs: pose.lungs) }
                if showCloud && !reduceMotion {
                    DriftingPetalsCanvas(petalCount: 8, speedMultiplier: 0.75, stage: stage)
                        .frame(width: size * 1.65, height: size * 1.45)
                }
                drawing(of: pose)
            }
            .frame(width: frameSize.width, height: frameSize.height)
        }
        .onAppear {
            guard !reduceMotion else { return }
            if greetsOnAppear || bowsOnAppear || mood == .celebrating { livelyMoments += 1 }
            if greetsOnAppear { motion.greet(hour: currentHour) }
            if bowsOnAppear { motion.bow() }
            if mood == .celebrating { motion.cheer() }
        }
        .onChange(of: glanceTrigger) { motion.noticeChange() }
        .onChange(of: sighTrigger) { motion.sigh() }
        .task(id: livelyMoments) {
            guard livelyMoments > 0 else { return }
            isLively = true
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { isLively = false }
        }
    }

    private func drawing(of pose: ZennyPose) -> some View {
        let artist = ZennyArtist(pose: pose, showsCloud: showCloud)
        let scale = self.scale
        let side = (ZennyArtist.side + Self.bleed * 2) * scale
        return Canvas { context, _ in
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: Self.bleed, y: Self.bleed)
            artist.draw(in: context)
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }

    private var input: ZennyInput {
        ZennyInput(
            mood: mood,
            eyesOpen: eyesOpen,
            floats: showCloud,
            breath: breath,
            stillness: stage.stillness,
            touch: touch.map(relativeToFace),
            hour: currentHour
        )
    }

    private var currentHour: Int { Calendar.current.component(.hour, from: .now) }

    // MARK: - Touch

    private var touchGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if touch == nil { livelyMoments += 1 }
                touch = value.location
            }
            .onEnded { value in
                touch = nil
                livelyMoments += 1
                if hypot(value.translation.width, value.translation.height) < 10 {
                    tapCount += 1
                    if !reduceMotion { motion.tap(whileDozing: mood == .sleepy) }
                }
            }
    }

    private func relativeToFace(_ point: CGPoint) -> ZennyPoint {
        let headWidth = 400 * scale
        let faceX = artOrigin.x + ZennyArtist.faceCenter.x * scale
        let faceY = artOrigin.y + ZennyArtist.faceCenter.y * scale
        return ZennyPoint(x: Double((point.x - faceX) / headWidth), y: Double((point.y - faceY) / headWidth))
    }

    // MARK: - Milestone Glow

    private func milestoneGlow(lungs: Double) -> some View {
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
            .scaleEffect(0.96 + 0.08 * lungs)
    }

    // MARK: - Circular Portrait Medallion

    private var portraitMedallion: some View {
        let artist = ZennyArtist(pose: ZennyMotion.stillPose(for: ZennyInput(mood: .portrait)), showsCloud: false)
        let scale = size / 500
        let center = CGPoint(x: size / 2, y: size * 0.55)
        return Canvas { context, _ in
            context.translateBy(x: center.x, y: center.y)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -ZennyArtist.faceCenter.x, y: -ZennyArtist.faceCenter.y)
            artist.draw(in: context)
        }
        .frame(width: size, height: size)
        .background(
            RadialGradient(
                colors: [ZenTheme.cardBg, ZenTheme.subtleSurface],
                center: .center,
                startRadius: 2,
                endRadius: size * 0.6
            )
        )
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(ZenTheme.cardBorder, lineWidth: max(1.5, size * 0.04))
        )
        .shadow(color: ZenTheme.cardShadow.opacity(0.35), radius: 2, y: 1.5)
    }
}

private extension JhanaStageVisual {
    var stillness: Double {
        switch self {
        case .foundation: return 0
        case .access: return 0.2
        case .firstJhana: return 0.35
        case .secondJhana: return 0.55
        case .thirdJhana: return 0.75
        case .fourthJhana: return 1
        }
    }
}
