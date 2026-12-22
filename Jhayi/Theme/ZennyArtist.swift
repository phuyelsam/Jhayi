import SwiftUI

/// Draws one `ZennyPose` as vector shapes in a 768 x 768 space. There is no artwork file behind him, so every part
/// can bend, stretch and turn.
struct ZennyArtist {
    static let side: CGFloat = 768
    static let faceCenter = CGPoint(x: 384, y: 264)

    /// Floor level, and the point he squashes and leans around.
    private static let ground: CGFloat = 738
    private static let middle: CGFloat = 384

    let pose: ZennyPose
    let showsCloud: Bool

    private let lungs: CGFloat
    private let rise: CGFloat

    init(pose: ZennyPose, showsCloud: Bool) {
        self.pose = pose
        self.showsCloud = showsCloud
        lungs = CGFloat(min(1.1, max(0, pose.lungs)))
        rise = lungs * 9 + CGFloat(pose[.shrug])
    }

    private func value(_ channel: ZennyChannel) -> CGFloat { CGFloat(pose[channel]) }

    func draw(in context: GraphicsContext) {
        let lift = value(.hop) + value(.float)
        if showsCloud {
            drawCloud(Self.backPuffs, y: 704 - lift * 0.5, in: context)
        } else {
            drawShadow(lift: lift, in: context)
        }

        var body = context
        let squash = value(.squash)
        body.translateBy(x: Self.middle, y: Self.ground - lift)
        body.rotate(by: .degrees(pose[.lean] * 0.8))
        body.scaleBy(x: 1 + squash * 0.75, y: 1 - squash)
        body.translateBy(x: -Self.middle, y: -Self.ground)

        drawHips(in: body)
        drawTorso(in: body)
        drawShins(in: body)

        var head = body
        head.translateBy(x: Self.middle + value(.headX), y: 424 - rise * 1.05 + value(.headY) + CGFloat(pose.blink) * 3)
        head.rotate(by: .degrees(pose[.tilt]))
        head.translateBy(x: 0, y: -160)
        drawHead(in: head)

        drawArm(side: -1, out: value(.leftOut), height: value(.leftHeight), turn: value(.leftTurn), in: body)
        drawArm(side: 1, out: value(.rightOut), height: value(.rightHeight), turn: value(.rightTurn), in: body)

        // The near side of the cloud laps over his feet, so he sits in it rather than in front of it.
        if showsCloud { drawCloud(Self.frontPuffs, y: 704 - lift * 0.5, in: context) }

        for spark in pose.sparks { drawSpark(spark, in: context) }
        if let dozing = pose.dozing { drawSnooze(at: dozing, in: context) }
    }

    // MARK: - Ground

    private func drawShadow(lift: CGFloat, in context: GraphicsContext) {
        let strength = min(1, max(0.35, 1 - lift / 260))
        let shadow = Path.oval(x: Self.middle, y: 742, rx: 205 * (0.75 + 0.25 * strength), ry: 17 * strength)
        context.fill(shadow, with: .color(.black.opacity(0.15 * Double(strength))))
    }

    private func drawCloud(_ puffs: [Puff], y: CGFloat, in context: GraphicsContext) {
        var cloud = context
        cloud.translateBy(x: Self.middle, y: y)
        cloud.scaleBy(x: 1 + lungs * 0.015, y: 1)
        var outline = Path()
        var fill = Path()
        for puff in puffs {
            outline.addPath(.oval(x: puff.x, y: puff.y, rx: puff.radius + 7, ry: puff.radius + 7))
            fill.addPath(.oval(x: puff.x, y: puff.y, rx: puff.radius, ry: puff.radius))
        }
        cloud.fill(outline, with: .color(Palette.cloudEdge))
        cloud.fill(fill, with: .color(Palette.cloud))
        for puff in puffs {
            let shade = Path.oval(x: puff.x, y: puff.y + puff.radius * 0.62, rx: puff.radius * 0.8, ry: puff.radius * 0.2)
            cloud.fill(shade, with: .color(Palette.cloudShade))
        }
    }

    private typealias Puff = (x: CGFloat, y: CGFloat, radius: CGFloat)

    private static let backPuffs: [Puff] = [
        (-272, 14, 52), (-196, -20, 70), (-60, -14, 66), (70, -20, 68), (200, -18, 68), (276, 16, 50)
    ]
    private static let frontPuffs: [Puff] = [
        (-218, 48, 42), (-140, 58, 50), (-48, 66, 52), (52, 64, 54), (146, 58, 50), (222, 48, 42)
    ]

    // MARK: - Body

    private func drawHips(in context: GraphicsContext) {
        for side: CGFloat in [-1, 1] {
            var hip = context
            hip.translateBy(x: Self.middle + side * 118, y: 664)
            hip.rotate(by: .radians(Double(side) * 0.16))
            hip.outlined(.oval(rx: 124, ry: 64), fill: Palette.fur)
        }
    }

    private func drawShins(in context: GraphicsContext) {
        for side: CGFloat in [1, -1] {
            var shin = context
            shin.translateBy(x: Self.middle + side * 92, y: 684)
            shin.rotate(by: .radians(-Double(side) * 0.13))

            // Toes peek out from under the other leg.
            var foot = shin
            foot.translateBy(x: -side * 112, y: 14)
            foot.rotate(by: .radians(side > 0 ? Double.pi : 0))
            for spread: CGFloat in [-0.42, 0, 0.42] {
                drawClaw(at: CGPoint(x: 0, y: spread * 30), angle: Double(spread) * 0.5, length: 30, width: 15, in: foot)
            }

            let leg = Path.oval(rx: 122, ry: 47)
            shin.fill(leg, with: .color(Palette.fur))
            var shading = shin
            shading.clip(to: leg)
            shading.fill(.oval(x: 0, y: 40, rx: 130, ry: 26), with: .color(Palette.furDark.opacity(0.5)))
            shading.fill(.oval(x: side * 45, y: -28, rx: 46, ry: 9), with: .color(Palette.furLight.opacity(0.5)))
            shin.stroke(leg, with: .color(Palette.ink), style: .rounded(8))
        }
    }

    private func drawTorso(in context: GraphicsContext) {
        let c = Self.middle
        let waist = 118 + lungs * 9
        let top = 402 - rise
        let chest = 440 - rise

        var torso = Path()
        torso.move(to: CGPoint(x: c - waist - 6, y: 628))
        torso.addCurve(
            to: CGPoint(x: c - 62, y: top),
            control1: CGPoint(x: c - waist - 16, y: 545),
            control2: CGPoint(x: c - 116, y: chest)
        )
        torso.addLine(to: CGPoint(x: c + 62, y: top))
        torso.addCurve(
            to: CGPoint(x: c + waist + 6, y: 628),
            control1: CGPoint(x: c + 116, y: chest),
            control2: CGPoint(x: c + waist + 16, y: 545)
        )
        torso.addQuadCurve(to: CGPoint(x: c - waist - 6, y: 628), control: CGPoint(x: c, y: 654))
        torso.closeSubpath()

        context.fill(torso, with: .color(Palette.robe))
        var robe = context
        robe.clip(to: torso)
        robe.fill(.oval(x: c + 128, y: 560, rx: 62, ry: 150), with: .color(Palette.robeDark.opacity(0.45)))

        var neck = Path()
        neck.move(to: CGPoint(x: c - 52, y: top - 6))
        neck.addLine(to: CGPoint(x: c + 52, y: top - 6))
        neck.addLine(to: CGPoint(x: c + 6, y: 486 - rise * 0.6))
        neck.closeSubpath()
        robe.fill(neck, with: .color(Palette.furDark))

        // The robe wraps, so the under-lapel stops where the other one crosses it.
        drawTrim(
            from: CGPoint(x: c - 66, y: top - 6), to: CGPoint(x: c - 6, y: 476 - rise * 0.5), bow: 8, width: 30, in: robe
        )
        drawTrim(from: CGPoint(x: c + 66, y: top - 6), to: CGPoint(x: c - 104, y: 596), bow: -8, width: 30, in: robe)

        var belt = Path()
        belt.move(to: CGPoint(x: 240, y: 598))
        belt.addQuadCurve(to: CGPoint(x: 528, y: 598), control: CGPoint(x: c, y: 632 + lungs * 5))
        robe.stroke(belt, with: .color(Palette.ink), style: .rounded(50))
        robe.stroke(belt, with: .color(Palette.robeLight), style: .rounded(38))

        context.stroke(torso, with: .color(Palette.ink), style: .rounded(8))
    }

    private func drawTrim(from start: CGPoint, to end: CGPoint, bow: CGFloat, width: CGFloat, in context: GraphicsContext) {
        var trim = Path()
        trim.move(to: start)
        trim.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2 + bow, y: (start.y + end.y) / 2 + 16))
        context.stroke(trim, with: .color(Palette.ink), style: .rounded(width + 12))
        context.stroke(trim, with: .color(Palette.robeLight), style: .rounded(width))
    }

    // MARK: - Arms

    private func drawArm(side: CGFloat, out: CGFloat, height: CGFloat, turn: CGFloat, in context: GraphicsContext) {
        let shoulder = CGPoint(x: Self.middle + side * 96, y: 452 - rise)
        let hand = CGPoint(x: Self.middle + side * out, y: height - rise * 0.3)
        let limb = ZennyLimb(shoulder: shoulder, hand: hand, side: side)

        let wrist = limb.point(0.93)
        let reach = atan2(hand.y - wrist.y, hand.x - wrist.x)
        var palm = context
        palm.translateBy(x: hand.x, y: hand.y)
        palm.rotate(by: .radians(Double(reach) + Double(side * turn) * .pi / 180))
        for spread: CGFloat in [-0.5, 0, 0.5] {
            drawClaw(at: CGPoint(x: 20, y: spread * 38), angle: Double(spread) * 0.5, length: 32, width: 16, in: palm)
        }
        let paw = Path.oval(x: 2, y: 0, rx: 33, ry: 30)
        palm.stroke(paw, with: .color(Palette.ink), style: .rounded(8))
        palm.fill(paw, with: .color(Palette.fur))

        context.stroke(limb.path(0.5, 0.97), with: .color(Palette.ink), style: StrokeStyle(lineWidth: 58))
        context.stroke(limb.path(0.45, 1), with: .color(Palette.fur), style: StrokeStyle(lineWidth: 43))
        let sleeve = limb.path(0, 0.5)
        context.stroke(sleeve, with: .color(Palette.ink), style: .rounded(82))
        context.stroke(sleeve, with: .color(Palette.robe), style: .rounded(67))

        let before = limb.point(0.52)
        let after = limb.point(0.56)
        let cuffCenter = limb.point(0.62)
        var cuff = context
        cuff.translateBy(x: cuffCenter.x, y: cuffCenter.y)
        cuff.rotate(by: .radians(Double(atan2(after.y - before.y, after.x - before.x))))
        cuff.outlined(.oval(rx: 15, ry: 43), fill: Palette.robeLight, width: 7)
    }

    private func drawClaw(at origin: CGPoint, angle: Double, length: CGFloat, width: CGFloat, in context: GraphicsContext) {
        var claw = context
        claw.translateBy(x: origin.x, y: origin.y)
        claw.rotate(by: .radians(angle))
        var curve = Path()
        curve.move(to: .zero)
        curve.addQuadCurve(to: CGPoint(x: length, y: 3), control: CGPoint(x: length * 0.6, y: -2))
        claw.stroke(curve, with: .color(Palette.ink), style: .rounded(width + 10))
        claw.stroke(curve, with: .color(Palette.claw), style: .rounded(width - 3))
    }

    // MARK: - Head

    private func drawHead(in context: GraphicsContext) {
        let yaw = value(.yaw)
        let pitch = value(.pitch)

        var sprout = context
        sprout.translateBy(x: yaw * -6, y: -150 - pitch * 4)
        sprout.rotate(by: .degrees(pose.sproutAngle))
        sprout.scaleBy(x: 2 - CGFloat(pose.sproutStretch), y: CGFloat(pose.sproutStretch))
        drawSprout(in: sprout)

        let skull = Self.skull
        context.fill(skull, with: .color(Palette.fur))
        var face = context
        face.clip(to: skull)

        var rim = Path(CGRect(x: -220, y: -200, width: 440, height: 400))
        rim.addPath(.oval(x: -8 - yaw * 4, y: -14, rx: 196, ry: 164))
        face.fill(rim, with: .color(Palette.furDark.opacity(0.55)), style: FillStyle(eoFill: true))

        var shine = face
        shine.translateBy(x: -92 - yaw * 10, y: -108)
        shine.rotate(by: .radians(-0.52))
        shine.fill(.oval(rx: 44, ry: 13), with: .color(Palette.furLight.opacity(0.75)))

        // Features nearer the viewer slide further as he turns, which reads as a round head.
        var mask = face
        mask.translateBy(x: yaw * 20, y: pitch * 15)
        mask.scaleBy(x: 1 - abs(yaw) * 0.04, y: 1)
        mask.fill(Self.mask, with: .color(Palette.cream))

        for side: CGFloat in [-1, 1] {
            let far = 1 - yaw * side * 0.09
            var patch = face
            patch.translateBy(x: side * 100 * far + yaw * 24, y: 6 + pitch * 17)
            patch.rotate(by: .radians(Double(side) * 0.5))
            patch.fill(.oval(rx: 76 * far, ry: 53), with: .color(Palette.patch))
        }
        context.stroke(skull, with: .color(Palette.ink), style: .rounded(8))

        let blush = min(1, max(0, pose[.blush]))
        if blush > 0.01 {
            for side: CGFloat in [-1, 1] {
                let cheek = Path.oval(x: side * 104 + yaw * 24, y: 76 + pitch * 16 - value(.joy) * 5, rx: 29, ry: 17)
                context.fill(cheek, with: .color(Palette.blush.opacity(0.5 * blush)))
            }
        }
        drawEye(side: -1, brow: value(.leftBrow), in: context)
        drawEye(side: 1, brow: value(.rightBrow), in: context)
        drawNose(in: context)
        drawMouth(in: context)
    }

    private static let skull: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -158))
        path.addCurve(to: CGPoint(x: 200, y: 6), control1: CGPoint(x: 118, y: -160), control2: CGPoint(x: 196, y: -92))
        path.addCurve(to: CGPoint(x: 0, y: 162), control1: CGPoint(x: 204, y: 104), control2: CGPoint(x: 118, y: 162))
        path.addCurve(to: CGPoint(x: -200, y: 6), control1: CGPoint(x: -118, y: 162), control2: CGPoint(x: -204, y: 104))
        path.addCurve(to: CGPoint(x: 0, y: -158), control1: CGPoint(x: -196, y: -92), control2: CGPoint(x: -118, y: -160))
        path.closeSubpath()
        return path
    }()

    private static let mask: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: -78))
        path.addCurve(to: CGPoint(x: 164, y: -14), control1: CGPoint(x: 50, y: -122), control2: CGPoint(x: 152, y: -96))
        path.addCurve(to: CGPoint(x: 0, y: 140), control1: CGPoint(x: 178, y: 84), control2: CGPoint(x: 104, y: 140))
        path.addCurve(to: CGPoint(x: -164, y: -14), control1: CGPoint(x: -104, y: 140), control2: CGPoint(x: -178, y: 84))
        path.addCurve(to: CGPoint(x: 0, y: -78), control1: CGPoint(x: -152, y: -96), control2: CGPoint(x: -50, y: -122))
        path.closeSubpath()
        return path
    }()

    private func drawSprout(in context: GraphicsContext) {
        let bend = CGFloat(pose.sproutAngle)
        var stem = Path()
        stem.move(to: CGPoint(x: 0, y: 8))
        stem.addQuadCurve(to: CGPoint(x: bend * 0.15, y: -34), control: CGPoint(x: -2, y: -16))
        context.stroke(stem, with: .color(Palette.leafEdge), style: .rounded(17))
        context.stroke(stem, with: .color(Palette.stem), style: .rounded(8))

        let leaves: [(angle: Double, scale: CGFloat, color: Color)] = [
            (-1.12, 0.92, Palette.leaf), (1.12, 0.92, Palette.leaf), (0.08, 1.12, Palette.leafLight)
        ]
        for leaf in leaves {
            var blade = context
            blade.translateBy(x: bend * 0.15, y: -30)
            blade.rotate(by: .radians(leaf.angle + pose.sproutAngle * 0.007))
            blade.scaleBy(x: leaf.scale, y: leaf.scale)
            blade.fill(Self.leaf, with: .color(leaf.color))
            blade.stroke(Self.leaf, with: .color(Palette.leafEdge), style: .rounded(6))
            var vein = Path()
            vein.move(to: CGPoint(x: 0, y: -6))
            vein.addLine(to: CGPoint(x: 0, y: -40))
            blade.stroke(vein, with: .color(Palette.leafEdge), style: .rounded(3))
        }
    }

    private static let leaf: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 4))
        path.addCurve(to: CGPoint(x: 0, y: -64), control1: CGPoint(x: -30, y: -14), control2: CGPoint(x: -22, y: -50))
        path.addCurve(to: CGPoint(x: 0, y: 4), control1: CGPoint(x: 22, y: -50), control2: CGPoint(x: 30, y: -14))
        path.closeSubpath()
        return path
    }()

    // MARK: - Eyes

    private func drawEye(side: CGFloat, brow: CGFloat, in context: GraphicsContext) {
        let yaw = value(.yaw)
        let widen = value(.eyeWiden)
        let blink = CGFloat(pose.blink)
        let far = 1 - yaw * side * 0.1
        let rx = 35 * far * (1 + widen * 0.1) * (1 + blink * 0.07)
        let ry = 41 * (1 + widen * 0.13)

        var eye = context
        eye.translateBy(x: side * 82 * far + yaw * 27, y: -8 + value(.pitch) * 19)

        // Each lid is one curve, travelling from open to a closed curve they share: a calm arc, or an upturned one
        // when he is delighted.
        let joy = min(1, max(0, value(.joy)))
        let closure = CGFloat(pose.eyeClosure)
        let upper = max(closure, joy)
        let lower = max(joy, closure * closure * closure)
        let delight = joy / max(0.001, joy + closure * (1 - joy))
        let closedCorner = Self.mix(12, 16, delight)
        let closedMiddle = Self.mix(38, -30, delight)
        let upperCorner = Self.mix(-ry - 6, closedCorner, upper)
        // The lid keeps its round top until late, because a flat half-closed lid looks cross.
        let upperMiddle = Self.mix(-ry - 22, closedMiddle, upper * upper * upper)
        let lowerCorner = Self.mix(ry + 6, closedCorner, lower)
        let lowerMiddle = Self.mix(ry + 22, closedMiddle, lower)

        if upper < 0.985 {
            let edge = rx + 9
            var opening = Path()
            opening.move(to: CGPoint(x: -edge, y: upperCorner))
            opening.addQuadCurve(to: CGPoint(x: edge, y: upperCorner), control: CGPoint(x: 0, y: upperMiddle))
            opening.addLine(to: CGPoint(x: edge, y: lowerCorner))
            opening.addQuadCurve(to: CGPoint(x: -edge, y: lowerCorner), control: CGPoint(x: 0, y: lowerMiddle))
            opening.closeSubpath()
            var visible = eye
            visible.clip(to: opening)
            drawEyeball(side: side, rx: rx, ry: ry, far: far, widen: widen, in: visible)
        }
        if upper > 0.06 {
            let inside = 1 - (upperCorner / ry) * (upperCorner / ry)
            let width = Self.mix(inside > 0 ? rx * inside.squareRoot() : 0, rx - 2, upper * upper)
            if width > 6 {
                var lid = Path()
                lid.move(to: CGPoint(x: -width, y: upperCorner))
                lid.addQuadCurve(to: CGPoint(x: width, y: upperCorner), control: CGPoint(x: 0, y: upperMiddle))
                eye.stroke(lid, with: .color(Palette.ink), style: .rounded(7.5))
            }
        }

        let raise = brow - blink * 0.1
        let worry = value(.worry)
        let browY = -62 - raise * 17 + closure * 5
        var arch = Path()
        arch.move(to: CGPoint(x: -side * 20, y: browY + 3 - worry * 12 + raise))
        arch.addQuadCurve(
            to: CGPoint(x: side * 25, y: browY + 7 + worry * 5),
            control: CGPoint(x: side * 2, y: browY - 11 - raise * 3)
        )
        eye.stroke(arch, with: .color(Palette.brow), style: .rounded(10))
    }

    private func drawEyeball(
        side: CGFloat, rx: CGFloat, ry: CGFloat, far: CGFloat, widen: CGFloat, in context: GraphicsContext
    ) {
        let ball = Path.oval(rx: rx, ry: ry)
        context.fill(ball, with: .color(Palette.eyeWhite))
        var inside = context
        inside.clip(to: ball)
        let radius = 25 * (1 - widen * 0.16)
        let x = value(.gazeX) * 11 - side * 3
        let y = value(.gazeY) * 13
        inside.fill(.oval(x: x, y: y, rx: radius * far, ry: radius * 1.1), with: .color(Palette.pupil))
        inside.fill(.oval(x: x + 8, y: y - 10, rx: 8.5, ry: 8.5), with: .color(.white))
        inside.fill(.oval(x: x - 8, y: y + 10, rx: 4, ry: 4), with: .color(.white))
        context.stroke(ball, with: .color(Palette.ink), style: .rounded(6))
    }

    private func drawNose(in context: GraphicsContext) {
        var nose = context
        nose.translateBy(x: value(.yaw) * 34, y: value(.pitch) * 24 + 34 - value(.mouthOpen) * 2)
        nose.outlined(.oval(rx: 29, ry: 19), fill: Palette.nose, width: 6)
        nose.fill(.oval(x: -8, y: -8, rx: 10, ry: 4.5), with: .color(.white.opacity(0.38)))
    }

    private func drawMouth(in context: GraphicsContext) {
        var mouth = context
        mouth.translateBy(x: value(.yaw) * 29, y: value(.pitch) * 24 + 74)
        let smile = value(.smile)
        let narrowing = value(.mouthWidth)
        let open = min(1.15, max(0, value(.mouthOpen)))
        let width = (36 + smile * 14) * (1 + narrowing * 0.75)
        let corner = -smile * 9

        guard open > 0.04 else {
            var line = Path()
            line.move(to: CGPoint(x: -width, y: corner))
            line.addQuadCurve(to: CGPoint(x: width, y: corner), control: CGPoint(x: 0, y: 6 + smile * 26))
            mouth.stroke(line, with: .color(Palette.ink), style: .rounded(7.5))
            return
        }

        let depth = 26 + open * 44
        let roof = smile * 12 + min(0, narrowing) * 26 * open
        var lips = Path()
        lips.move(to: CGPoint(x: -width, y: corner))
        lips.addQuadCurve(to: CGPoint(x: width, y: corner), control: CGPoint(x: 0, y: roof))
        lips.addCurve(
            to: CGPoint(x: -width, y: corner),
            control1: CGPoint(x: width * 0.9, y: depth),
            control2: CGPoint(x: -width * 0.9, y: depth)
        )
        lips.closeSubpath()
        mouth.fill(lips, with: .color(Palette.mouth))
        var inside = mouth
        inside.clip(to: lips)
        inside.fill(.oval(x: 0, y: 26 + open * 32, rx: width * 0.66, ry: 22), with: .color(Palette.tongue))
        mouth.stroke(lips, with: .color(Palette.ink), style: .rounded(7))
    }

    // MARK: - Extras

    private func drawSpark(_ spark: ZennySpark, in context: GraphicsContext) {
        let progress = CGFloat(spark.progress)
        let left = 1 - progress
        let travelled = CGFloat(spark.distance) * (1 - left * left * left)
        let size = CGFloat(spark.size * sin(Double.pi * min(1, spark.progress * 1.05)))
        guard size > 0 else { return }
        let angle = CGFloat(spark.angle)
        var star = context
        star.translateBy(
            x: Self.middle + cos(angle) * travelled,
            y: 330 + sin(angle) * travelled * 0.95 + progress * progress * 60
        )
        star.rotate(by: .radians(spark.progress * 2))
        var path = Path()
        for index in 0..<8 {
            let radius = index.isMultiple(of: 2) ? size : size * 0.42
            let turn = CGFloat(index) * .pi / 4
            let point = CGPoint(x: cos(turn) * radius, y: sin(turn) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        star.fill(path, with: .color(Palette.sparks[spark.colorIndex % Palette.sparks.count]))
    }

    private func drawSnooze(at time: Double, in context: GraphicsContext) {
        for index in 0..<3 {
            let progress = (time / 3.2 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let drift = sin(progress * 5 + Double(index)) * 14 + progress * 50
            let size = CGFloat(12 + progress * 18)
            var letter = context
            letter.opacity = sin(Double.pi * progress) * 0.85
            letter.translateBy(x: CGFloat(560 + drift), y: CGFloat(170 - progress * 130))
            letter.rotate(by: .radians(-0.15))
            var path = Path()
            path.move(to: CGPoint(x: -size, y: -size))
            path.addLine(to: CGPoint(x: size, y: -size))
            path.addLine(to: CGPoint(x: -size, y: size))
            path.addLine(to: CGPoint(x: size, y: size))
            letter.stroke(path, with: .color(Palette.snooze), style: .rounded(8))
        }
    }

    private static func mix(_ from: CGFloat, _ to: CGFloat, _ amount: CGFloat) -> CGFloat {
        from + (to - from) * amount
    }
}

/// A bendy arm: one curve from shoulder to hand, pulled outward at the elbow.
private struct ZennyLimb {
    let shoulder: CGPoint
    let hand: CGPoint
    let elbow: CGPoint

    init(shoulder: CGPoint, hand: CGPoint, side: CGFloat) {
        self.shoulder = shoulder
        self.hand = hand
        let dx = hand.x - shoulder.x
        let dy = hand.y - shoulder.y
        let distance = max(1, hypot(dx, dy))
        let half = distance / 2
        let upperArm: CGFloat = 142
        let slack = max(0, upperArm * upperArm - half * half).squareRoot() * 0.675
        let normal = CGPoint(x: -dy / distance, y: dx / distance)
        let bend = normal.x * side + normal.y * 0.35 > 0 ? slack : -slack
        // Raised arms swing wide so they frame the face instead of crossing it.
        let raised = min(1, max(0, (470 - hand.y) / 220))
        let lift = raised * raised * (3 - 2 * raised)
        elbow = CGPoint(
            x: (shoulder.x + hand.x) / 2 + normal.x * bend + side * 78 * lift,
            y: (shoulder.y + hand.y) / 2 + normal.y * bend + 34 * lift
        )
    }

    func point(_ t: CGFloat) -> CGPoint {
        let u = 1 - t
        let a = u * u
        let b = 2 * u * t
        let c = t * t
        return CGPoint(
            x: a * shoulder.x + b * elbow.x + c * hand.x,
            y: a * shoulder.y + b * elbow.y + c * hand.y
        )
    }

    func path(_ start: CGFloat, _ end: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(start))
        for index in 1...14 {
            path.addLine(to: point(start + (end - start) * CGFloat(index) / 14))
        }
        return path
    }
}

private enum Palette {
    static let ink = hex(0x4F2B1E)
    static let fur = hex(0xC2926B)
    static let furLight = hex(0xD5A981)
    static let furDark = hex(0xA87650)
    static let patch = hex(0x8F6A4E)
    static let brow = hex(0x7A5238)
    static let cream = hex(0xFCEBD0)
    static let claw = hex(0xF3E3C3)
    static let robe = hex(0xE3A347)
    static let robeLight = hex(0xF6C469)
    static let robeDark = hex(0xC98735)
    static let nose = hex(0x5B3527)
    static let eyeWhite = hex(0xFFFDF8)
    static let pupil = hex(0x3A1D14)
    static let mouth = hex(0x6B2420)
    static let tongue = hex(0xEE8D7C)
    static let blush = hex(0xF0785F)
    static let stem = hex(0x86BF52)
    static let leaf = hex(0x8FCA5B)
    static let leafLight = hex(0xA3DA6C)
    static let leafEdge = hex(0x3F6B2A)
    static let cloud = hex(0xF3F9FD)
    static let cloudEdge = hex(0x79A9CC)
    static let cloudShade = hex(0xCFE4F1)
    static let snooze = hex(0x7D6BB0)
    static let sparks = [hex(0xFFC845), hex(0xFF8F6B), hex(0x7CC36A)]

    private static func hex(_ value: UInt32) -> Color {
        Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

private extension Path {
    static func oval(x: CGFloat = 0, y: CGFloat = 0, rx: CGFloat, ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }
}

private extension StrokeStyle {
    static func rounded(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

private extension GraphicsContext {
    func outlined(_ path: Path, fill color: Color, width: CGFloat = 8) {
        fill(path, with: .color(color))
        stroke(path, with: .color(Palette.ink), style: .rounded(width))
    }
}
