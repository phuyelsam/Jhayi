import SwiftUI

/// Zenny, drawn from separate layers and brought to life by `ZennyMotion`.
///
/// The head, nose, sprout, torso and body are artwork cut by `scripts/build_zenny_layers.py`; the eyes, eyelids
/// and mouth are drawn here so they can look, blink and smile. Pauses when the app is inactive, holds a still pose
/// when Reduce Motion is on, and is hidden from VoiceOver because he is decorative.
struct ZennyMascotView: View {
    var mood: ZennyMood = .idle
    var size: CGFloat = 140
    var showCloud: Bool = false
    var stage: JhanaStageVisual = .foundation
    /// A breath for Zenny to follow exactly. `nil` lets him breathe on his own.
    var breath: ZennyBreath?
    /// Overrides whether his eyes are open. `nil` follows the mood.
    var eyesOpen: Bool?
    /// Follows a finger and enjoys being tapped or stroked. Leave off inside buttons.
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

    /// The meditating artwork is cut to sit in the cloud, so the two always go together.
    private var sitsOnCloud: Bool { mood == .meditating || showCloud }

    private var artSide: CGFloat {
        sitsOnCloud ? size * (showCloud ? 1.38 : 1.18) : size * 1.15
    }

    private var frameSize: CGSize {
        showCloud ? CGSize(width: size * 1.55, height: size * 1.42) : CGSize(width: size * 1.18, height: size * 1.18)
    }

    var body: some View {
        Group {
            if mood == .portrait {
                portraitMedallion
            } else if isInteractive {
                rig
                    .contentShape(Rectangle())
                    .gesture(touchGesture)
                    .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.6), trigger: tapCount)
            } else {
                rig
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Living Rig

    private var rig: some View {
        TimelineView(.animation(
            minimumInterval: isInteractive ? 1.0 / 60.0 : 1.0 / 30.0,
            paused: reduceMotion || scenePhase != .active
        )) { context in
            let pose = reduceMotion ? stillPose : motion.pose(at: context.date.timeIntervalSinceReferenceDate, input: input)
            ZStack {
                if mood == .celebrating { milestoneGlow(pose: pose) }
                if showCloud && !reduceMotion {
                    DriftingPetalsCanvas(petalCount: 8, speedMultiplier: 0.75, stage: stage)
                        .frame(width: size * 1.65, height: size * 1.45)
                }
                Canvas { ctx, canvas in
                    let scale = artSide / ZennyArt.side
                    ctx.translateBy(x: (canvas.width - artSide) / 2, y: (canvas.height - artSide) / 2)
                    ctx.scaleBy(x: scale, y: scale)
                    ZennyArt.draw(pose, onCloud: sitsOnCloud, followsBreath: breath != nil, in: ctx)
                }
            }
            .frame(width: frameSize.width, height: frameSize.height)
        }
        .onAppear {
            if greetsOnAppear { motion.greet(hour: currentHour) }
            if bowsOnAppear { motion.bow() }
        }
        .onChange(of: glanceTrigger) { motion.noticeChange() }
        .onChange(of: sighTrigger) { motion.sigh() }
    }

    private var input: ZennyInput {
        ZennyInput(
            mood: mood,
            eyesOpen: eyesOpen,
            breath: breath,
            stillness: stage.stillness,
            touch: touch.map(relativeToFace),
            hour: currentHour
        )
    }

    private var stillPose: ZennyPose {
        let awake = eyesOpen ?? (mood != .meditating)
        return ZennyPose(
            lungs: breath?.fullness ?? 0.3,
            eyeOpen: awake && mood != .celebrating ? (mood == .sleepy ? 0.45 : 1) : 0,
            eyeJoy: mood == .celebrating ? 1 : 0,
            smile: mood == .celebrating ? 1 : 0.4
        )
    }

    private var currentHour: Int { Calendar.current.component(.hour, from: .now) }

    // MARK: - Touch

    private var touchGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { touch = $0.location }
            .onEnded { value in
                touch = nil
                if hypot(value.translation.width, value.translation.height) < 10 {
                    tapCount += 1
                    motion.tap()
                }
            }
    }

    private func relativeToFace(_ point: CGPoint) -> ZennyPoint {
        let face = ZennyArt.faceCenter(onCloud: sitsOnCloud)
        let scale = artSide / ZennyArt.side
        let x = (frameSize.width - artSide) / 2 + face.x * scale
        let y = (frameSize.height - artSide) / 2 + face.y * scale
        let headWidth = 400 * scale * (sitsOnCloud ? ZennyArt.cloudHeadScale : 1)
        return ZennyPoint(x: (point.x - x) / headWidth, y: (point.y - y) / headWidth)
    }

    // MARK: - Milestone Glow (Calm, Never Manic)

    private func milestoneGlow(pose: ZennyPose) -> some View {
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
            .scaleEffect(0.96 + 0.08 * pose.lungs)
    }

    // MARK: - Circular Portrait Medallion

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

// MARK: - Drawing

/// Places every layer in the shared 768 x 768 space of the artwork.
private enum ZennyArt {
    static let side: CGFloat = 768
    static let cloudHeadScale: CGFloat = 0.782

    private static let canvas = CGRect(x: 0, y: 0, width: side, height: side)
    private static let ink = Color(.sRGB, red: 0.31, green: 0.17, blue: 0.12, opacity: 1)
    private static let eye = Color(.sRGB, red: 0.29, green: 0.16, blue: 0.12, opacity: 1)
    private static let cheek = Color(.sRGB, red: 0.95, green: 0.52, blue: 0.42, opacity: 1)

    static func faceCenter(onCloud: Bool) -> CGPoint {
        onCloud ? CGPoint(x: 383, y: 238) : CGPoint(x: 384, y: 275)
    }

    static func draw(_ pose: ZennyPose, onCloud: Bool, followsBreath: Bool, in context: GraphicsContext) {
        var ctx = context
        let lungs = CGFloat(pose.lungs)
        let base = CGPoint(x: 384, y: onCloud ? 640 : 735)
        let belt: CGFloat = onCloud ? 484 : 590
        let shoulders: CGFloat = onCloud ? 345 : 405

        if !onCloud {
            let ground = CGRect(x: 384 - 235, y: 712, width: 470, height: 46)
            ctx.fill(Path(ellipseIn: ground), with: .radialGradient(
                Gradient(colors: [.black.opacity(0.16), .clear]),
                center: CGPoint(x: ground.midX, y: ground.midY),
                startRadius: 40,
                endRadius: 235
            ))
        }

        // The whole of him sways a little, and floats if he is on the cloud. A followed breath is drawn larger.
        ctx.translateBy(x: 0, y: onCloud ? 10 - lungs * (followsBreath ? 26 : 13) : 0)
        ctx.rotate(degrees: pose.sway, around: base)
        if followsBreath {
            ctx.scale(x: 0.96 + 0.08 * lungs, y: 0.96 + 0.08 * lungs, around: base)
        }

        if onCloud {
            var cloud = ctx
            cloud.scale(x: 1 + 0.012 * lungs, y: 1 - 0.01 * lungs, around: CGPoint(x: 384, y: 600))
            cloud.drawLayer("ZennyMedCloud")
        }
        ctx.drawLayer(onCloud ? "ZennyRigMedBody" : "ZennyRigBody")

        let rise = 0.045 * lungs
        var torso = ctx
        torso.scale(x: 1 + 0.008 * lungs, y: 1 + rise, around: CGPoint(x: 384, y: belt))
        torso.drawLayer(onCloud ? "ZennyRigMedTorso" : "ZennyRigTorso")

        var head = ctx
        head.translateBy(x: 0, y: -(belt - shoulders) * rise)
        if onCloud {
            // Moves the head from its place on the seated body to the cloud body's shoulders.
            head.translateBy(x: 383, y: 357)
            head.scaleBy(x: cloudHeadScale, y: cloudHeadScale)
            head.translateBy(x: -384, y: -426)
        }
        head.translateBy(x: CGFloat(pose.headX), y: CGFloat(pose.headY))
        head.rotate(degrees: pose.headTilt, around: CGPoint(x: 384, y: 400))
        drawHead(pose, in: head)
    }

    private static func drawHead(_ pose: ZennyPose, in head: GraphicsContext) {
        head.drawLayer("ZennyRigHead")

        var sprout = head
        let root = CGPoint(x: 381, y: 122)
        sprout.rotate(degrees: pose.sproutAngle, around: root)
        sprout.scale(x: 2 - CGFloat(pose.sproutStretch), y: CGFloat(pose.sproutStretch), around: root)
        sprout.drawLayer("ZennyRigSprout")

        let look = CGPoint(x: pose.gazeX, y: pose.gazeY)

        if pose.blush > 0.01 {
            for x: CGFloat in [268, 500] {
                let center = CGPoint(x: x + look.x * 4, y: 338 + look.y * 3)
                head.fill(
                    Path(ellipseIn: CGRect(x: center.x - 34, y: center.y - 24, width: 68, height: 48)),
                    with: .radialGradient(
                        Gradient(colors: [cheek.opacity(0.5 * pose.blush), cheek.opacity(0)]),
                        center: center,
                        startRadius: 2,
                        endRadius: 34
                    )
                )
            }
        }

        // The nose sits forward of the face, so it travels a little further when he turns.
        drawEye(at: CGPoint(x: 299 + look.x * 11, y: 264 + look.y * 9), pose: pose, in: head)
        drawEye(at: CGPoint(x: 468 + look.x * 11, y: 264 + look.y * 9), pose: pose, in: head)
        var nose = head
        nose.translateBy(x: look.x * 8, y: look.y * 6)
        nose.drawLayer("ZennyRigNose")

        let smile = CGFloat(pose.smile)
        let mouth = CGPoint(x: 384.5 + look.x * 7, y: 318 - smile * 3 + look.y * 5)
        var lips = Path()
        lips.move(to: CGPoint(x: mouth.x - 38 - 8 * smile, y: mouth.y))
        lips.addQuadCurve(
            to: CGPoint(x: mouth.x + 38 + 8 * smile, y: mouth.y),
            control: CGPoint(x: mouth.x, y: mouth.y + 20 + 18 * smile)
        )
        head.stroke(lips, with: .color(ink), style: StrokeStyle(lineWidth: 6.5, lineCap: .round))
    }

    private static func drawEye(at center: CGPoint, pose: ZennyPose, in head: GraphicsContext) {
        let closed = 1 - CGFloat(pose.eyeOpen)
        let joy = CGFloat(pose.eyeJoy)

        // One curve is the eyelid all the way from open (above the eye) to closed (a resting or a delighted arc).
        let cornerY = center.y - 14 + closed * (12 + 8 * joy)
        let middleY = center.y - 44 + closed * closed * (66 - 44 * joy)
        var lid = Path()
        lid.move(to: CGPoint(x: center.x - 25, y: cornerY))
        lid.addQuadCurve(to: CGPoint(x: center.x + 25, y: cornerY), control: CGPoint(x: center.x, y: middleY))

        if closed < 0.95 {
            var belowLid = lid
            belowLid.addLine(to: CGPoint(x: center.x + 25, y: center.y + 40))
            belowLid.addLine(to: CGPoint(x: center.x - 25, y: center.y + 40))
            belowLid.closeSubpath()

            var ball = head
            ball.clip(to: belowLid)
            let radius = 24.5 * (1 + 0.06 * CGFloat(pose.browLift))
            let height = radius * (1 - closed * closed)
            ball.fill(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y + 6 * closed - height, width: radius * 2, height: height * 2)),
                with: .color(eye)
            )
            ball.fill(
                Path(ellipseIn: CGRect(x: center.x + 1 + CGFloat(pose.gazeX) * 3, y: center.y - 17 + CGFloat(pose.gazeY) * 3, width: 13, height: 14)),
                with: .color(.white)
            )
        }
        if closed > 0.02 {
            head.stroke(
                lid,
                with: .color(ink.opacity(Double(min(1, closed * 3)))),
                style: StrokeStyle(lineWidth: 6.5, lineCap: .round)
            )
        }
    }

    // MARK: Layers

    fileprivate static func image(_ name: String) -> Image {
        Image(name).interpolation(.high)
    }

    fileprivate static var bounds: CGRect { canvas }
}

private extension GraphicsContext {
    func drawLayer(_ name: String) {
        draw(ZennyArt.image(name), in: ZennyArt.bounds)
    }

    mutating func rotate(degrees: Double, around pivot: CGPoint) {
        translateBy(x: pivot.x, y: pivot.y)
        rotate(by: .degrees(degrees))
        translateBy(x: -pivot.x, y: -pivot.y)
    }

    mutating func scale(x: CGFloat, y: CGFloat, around pivot: CGPoint) {
        translateBy(x: pivot.x, y: pivot.y)
        scaleBy(x: x, y: y)
        translateBy(x: -pivot.x, y: -pivot.y)
    }
}
