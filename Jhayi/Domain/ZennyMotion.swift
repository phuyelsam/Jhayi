import Foundation

/// What Zenny is doing overall. Gestures, glances and blinks are layered on top by `ZennyMotion`.
enum ZennyMood: Sendable {
    case idle
    case meditating
    case celebrating
    case portrait
    case sleepy
}

/// An outside breath for Zenny to follow exactly, such as one phase of a Breath Lab practice.
struct ZennyBreath: Equatable, Sendable {
    /// Lung fullness to reach, 0 (empty) to 1 (full).
    var fullness: Double
    var duration: TimeInterval
}

struct ZennyPoint: Equatable, Sendable {
    var x: Double
    var y: Double
}

/// Everything the view knows this frame that Zenny can respond to.
struct ZennyInput: Equatable, Sendable {
    var mood: ZennyMood = .idle
    /// Overrides whether the eyes are open. `nil` follows the mood.
    var eyesOpen: Bool?
    /// Lifts him off the ground, on his cloud.
    var floats: Bool = false
    var breath: ZennyBreath?
    /// Deeper stages move less and more slowly. 0 is lively, 1 is almost still.
    var stillness: Double = 0
    /// Finger position relative to the middle of the face, in head-widths. `nil` when nobody is touching.
    var touch: ZennyPoint?
    /// Local hour, used for morning stretches and late-night drowsiness.
    var hour: Int = 12

    var isAwake: Bool { eyesOpen ?? (mood != .meditating) }

    var isDrowsy: Bool {
        mood == .sleepy || (mood == .idle && eyesOpen == nil && (hour >= 22 || hour < 5))
    }
}

/// Everything about Zenny that can move. Distances are in the 768-point drawing space, angles in degrees.
enum ZennyChannel: Int, CaseIterable, Sendable {
    case hop, squash, lean, float
    case headX, headY, tilt, yaw, pitch, shrug
    /// Hands are placed by their distance out from the centre line and their height; elbows follow.
    case leftOut, leftHeight, leftTurn, rightOut, rightHeight, rightTurn
    case lids, joy, eyeWiden, gazeX, gazeY
    case leftBrow, rightBrow, worry
    case smile, mouthOpen, mouthWidth, blush

    /// Where it settles, and the spring that takes it there. Loose springs overshoot, which gives follow-through.
    var spring: (rest: Double, stiffness: Double, damping: Double) {
        switch self {
        case .hop: return (0, 260, 24)
        case .squash: return (0, 330, 19)
        case .lean: return (0, 70, 9)
        case .float: return (0, 20, 8)
        case .headX: return (0, 90, 12)
        case .headY: return (0, 120, 13)
        case .tilt: return (0, 85, 10)
        case .yaw, .pitch: return (0, 95, 15)
        case .shrug: return (0, 140, 14)
        case .leftOut, .rightOut: return (172, 190, 18)
        case .leftHeight, .rightHeight: return (618, 190, 18)
        case .leftTurn, .rightTurn: return (0, 150, 13)
        case .lids: return (0, 160, 24)
        case .joy: return (0, 260, 28)
        case .eyeWiden: return (0, 260, 20)
        case .gazeX, .gazeY: return (0, 900, 52)
        case .leftBrow, .rightBrow: return (0, 200, 18)
        case .worry: return (0, 120, 18)
        case .smile: return (0.55, 150, 18)
        case .mouthOpen: return (0, 240, 22)
        case .mouthWidth: return (0, 200, 20)
        case .blush: return (0, 25, 10)
        }
    }
}

struct ZennySpark: Equatable, Sendable {
    /// 0 when it appears, 1 when it is gone.
    var progress: Double
    var angle: Double
    var distance: Double
    var size: Double
    var colorIndex: Int
}

/// One frame of Zenny.
struct ZennyPose: Equatable, Sendable {
    private var values: [Double] = ZennyChannel.allCases.map { $0.spring.rest }

    /// Lung fullness, 0 to a little over 1.
    var lungs: Double = 0.3
    /// 0 with the lids where the pose has them, 1 at the middle of a blink.
    var blink: Double = 0
    var sproutAngle: Double = 0
    var sproutStretch: Double = 1
    var sparks: [ZennySpark] = []
    /// Seconds he has been dozing, for the drifting Zs. `nil` when he is not.
    var dozing: Double?

    subscript(channel: ZennyChannel) -> Double {
        get { values[channel.rawValue] }
        set { values[channel.rawValue] = newValue }
    }

    mutating func set(_ changes: [ZennyChannel: Double]) {
        for (channel, value) in changes { self[channel] = value }
    }

    /// How closed the eyes are once a blink is counted: 0 open, 1 closed.
    var eyeClosure: Double {
        let lids = min(1, max(0, self[.lids]))
        return 1 - (1 - lids) * (1 - blink)
    }
}

/// Zenny's inner life. Give it the time and what is happening, and it returns a pose.
///
/// Gestures set target poses and every channel springs toward them at its own pace, so arms trail the body and the
/// sprout trails the head. Between gestures he breathes, shifts his weight, glances about and blinks at irregular
/// moments, so he never visibly loops. The class has no UI dependency, which keeps it testable.
final class ZennyMotion {
    private static let step = 1.0 / 120.0

    private var random: SeededGenerator
    private var clock = 0.0
    private var lastTime: Double?
    private var pose = ZennyPose()
    private var velocity = [Double](repeating: 0, count: ZennyChannel.allCases.count)
    private var sproutVelocity = 0.0

    private struct Performance {
        let gesture: ZennyGesture
        let start: Double
        var nextKey = 0
        var held: [ZennyChannel: Double] = [:]
        var hasSparked = false
        var hasFlicked = false
    }

    private struct Spark {
        let start: Double
        let angle: Double
        let distance: Double
        let size: Double
        let colorIndex: Int
    }

    private var performance: Performance?
    private var nextIdleGesture = 2.4
    private var recentGestures: [Int] = []
    private var sparks: [Spark] = []

    private var nextBlink = 1.3
    private var blinkStart = -10.0
    private var nextGlance = 1.8
    private var glance = ZennyPoint(x: 0, y: 0)
    private var glanceEnds = 0.0

    private var mood: ZennyMood?
    private var moodStart = 0.0
    private var breathPhase = 0.0
    private var breathTarget: ZennyBreath?
    private var breathFrom = 0.3
    private var breathStart = 0.0
    private var sighStart = -100.0

    private var strokeDistance = 0.0
    private var lastTouch: ZennyPoint?

    init(seed: UInt64 = .random(in: 1...UInt64.max)) {
        random = SeededGenerator(state: seed)
    }

    // MARK: - Moments

    /// A wave when a screen appears, or a good stretch first thing in the morning.
    func greet(hour: Int) {
        perform((5..<10).contains(hour) ? .stretch : .wave)
    }

    /// A poke: he giggles, or jumps if he was dozing.
    func tap(whileDozing: Bool = false) {
        sproutVelocity += roll(0, 1) < 0.5 ? 420 : -420
        perform(whileDozing ? .startle : .giggle)
    }

    /// A slow bow with palms together, used when a practice ends.
    func bow() { perform(.bow) }

    func cheer() { perform(.cheer) }

    /// One deeper, softer breath out, used when the sitter whispers that something is difficult.
    func sigh() { sighStart = clock }

    /// A quick look down at the controls when the sitter changes something there.
    func noticeChange() {
        glance = ZennyPoint(x: 0.35, y: 0.9)
        glanceEnds = clock + 1.1
        nextGlance = clock + 2.5
        blink()
    }

    private func perform(_ gesture: ZennyGesture) {
        performance = Performance(gesture: gesture, start: clock)
        nextIdleGesture = clock + gesture.length + roll(2, 4.5)
    }

    // MARK: - Frame

    func pose(at time: TimeInterval, input: ZennyInput) -> ZennyPose {
        // After a pause (app in background) carry on from here instead of racing to catch up.
        let elapsed = min(0.1, max(0, time - (lastTime ?? time)))
        if lastTime == nil {
            // Appear already settled in the mood, rather than closing his eyes or lifting off on arrival.
            mood = input.mood
            settle(input)
        }
        lastTime = time
        let steps = Int((elapsed / Self.step).rounded(.up))
        for _ in 0..<steps {
            advance(input: input, dt: elapsed / Double(steps))
        }
        return currentPose(input: input)
    }

    /// The unmoving pose for Reduce Motion and portraits.
    static func stillPose(for input: ZennyInput) -> ZennyPose {
        let motion = ZennyMotion(seed: 1)
        motion.settle(input)
        var pose = motion.pose
        pose.lungs = input.breath?.fullness ?? 0.3
        return pose
    }

    private func settle(_ input: ZennyInput) {
        let resting = basePose(input)
        for channel in ZennyChannel.allCases { pose[channel] = resting[channel] }
    }

    private func advance(input: ZennyInput, dt: Double) {
        clock += dt
        if input.mood != mood {
            mood = input.mood
            moodStart = clock
            performance = nil
            nextIdleGesture = clock + 2.5
            blink()
        }
        updateTouch(input.touch)
        updatePerformance()
        if input.isAwake { updateIdleLife(input: input) }
        updateBreath(input: input, dt: dt)

        let target = targetPose(input)
        for channel in ZennyChannel.allCases {
            var (_, stiffness, damping) = channel.spring
            // Settling into a sit, the eyes close and open slowly rather than snapping.
            if channel == .lids && input.mood == .meditating { (stiffness, damping) = (9, 6) }
            let index = channel.rawValue
            velocity[index] += ((target[channel] - pose[channel]) * stiffness - velocity[index] * damping) * dt
            pose[channel] += velocity[index] * dt
        }
        updateSprout(calm: calm(input), dt: dt)
        sparks.removeAll { clock - $0.start > 1.1 }
    }

    private func currentPose(input: ZennyInput) -> ZennyPose {
        var frame = pose
        frame.blink = blinkClosure()
        frame.dozing = input.mood == .sleepy && clock - moodStart > 1.2 ? clock - moodStart : nil
        frame.sparks = sparks.map { spark in
            ZennySpark(
                progress: clamp((clock - spark.start) / 1.1),
                angle: spark.angle,
                distance: spark.distance,
                size: spark.size,
                colorIndex: spark.colorIndex
            )
        }
        return frame
    }

    // MARK: - Targets

    /// How much he moves at rest: a little when meditating, less in deeper stages.
    private func calm(_ input: ZennyInput) -> Double {
        (input.mood == .meditating ? 0.35 : 1) * (1 - 0.7 * clamp(input.stillness))
    }

    /// The pose each mood returns to.
    private func basePose(_ input: ZennyInput) -> ZennyPose {
        var target = ZennyPose()
        if !input.isAwake { target[.lids] = 1 }
        if input.floats { target[.float] = 38 }
        switch input.mood {
        case .meditating:
            target.set([.smile: 0.75, .leftOut: 192, .rightOut: 192, .leftHeight: 596, .rightHeight: 596])
            target.set([.leftBrow: 0.15, .rightBrow: 0.15])
        case .celebrating:
            target.set([.smile: 1, .blush: 0.5, .leftBrow: 0.4, .rightBrow: 0.4])
        case .sleepy:
            target.set([.smile: 0.3, .lids: 0.5, .leftBrow: -0.3, .rightBrow: -0.3])
        case .idle, .portrait:
            if input.isDrowsy { target[.lids] = 0.3 }
        }
        return target
    }

    private func targetPose(_ input: ZennyInput) -> ZennyPose {
        var target = basePose(input)

        // Weight shifts and head drift, on slow waves that never line up.
        let calm = self.calm(input)
        target[.lean] += (sin(clock * 0.62) * 1.5 + sin(clock * 1.03 + 1) * 0.7) * calm
        target[.tilt] += (sin(clock * 0.71 + 0.6) * 2.2 + sin(clock * 1.27)) * calm
        target[.headX] += sin(clock * 0.53 + 2) * 4 * calm
        target[.leftHeight] += sin(clock * 0.8) * 4 * calm
        target[.rightHeight] += sin(clock * 0.74 + 1.4) * 4 * calm
        if input.floats { target[.float] += sin(clock * 0.8) * 9 * (1 - 0.5 * clamp(input.stillness)) }

        if input.breath != nil {
            // Breathing with someone, he shows it with his whole body.
            target[.float] += pose.lungs * 22
            target[.squash] -= (pose.lungs - 0.4) * 0.1
            target[.shrug] += pose.lungs * 12
        }

        if input.mood == .sleepy { doze(&target) }
        if input.isAwake && input.mood != .sleepy {
            if clock < glanceEnds {
                target[.gazeX] = glance.x
                target[.gazeY] = glance.y
            }
            // The head follows the eyes, a little later and not as far.
            target[.yaw] += target[.gazeX] * 0.55
            target[.pitch] += target[.gazeY] * 0.4
            target[.tilt] += target[.gazeX] * 3
        }
        if let held = performance?.held { target.set(held) }
        if let touch = input.touch, input.isAwake { respond(to: touch, target: &target) }
        return target
    }

    /// Sinks slowly, catches himself with a start, and begins again.
    private func doze(_ target: inout ZennyPose) {
        let cycle = (clock - moodStart).truncatingRemainder(dividingBy: 6.4)
        if cycle < 4.6 {
            let sink = smooth(cycle / 4.6)
            target[.lids] = 0.5 + 0.5 * min(1, sink * 1.3)
            target[.headY] = sink * 40
            target[.pitch] = sink * 0.8
            target[.squash] = sink * 0.06
            target[.tilt] += sink * 12
            target[.mouthWidth] = -0.4
            target[.mouthOpen] = cycle > 2.4 ? 0.22 : 0
        } else if cycle < 5.3 {
            target.set([.lids: 0.1, .headY: -12, .squash: -0.05, .eyeWiden: 0.5, .leftBrow: 0.8, .rightBrow: 0.8])
        }
    }

    private func respond(to touch: ZennyPoint, target: inout ZennyPose) {
        let side = clamp(touch.x, -1, 1)
        if performance == nil {
            target[.gazeX] = clamp(touch.x * 1.5, -1, 1)
            target[.gazeY] = clamp(touch.y * 1.5, -1, 1)
            target[.yaw] = clamp(touch.x * 1.1, -1, 1)
            target[.pitch] = clamp(touch.y * 0.9, -1, 1)
            target[.tilt] += side * 5
            target[.headX] += side * 10
        }
        if strokeDistance > 0.8 {
            // Leans into the hand.
            target.set([.joy: 1, .smile: 1, .blush: 1, .shrug: 8, .mouthOpen: 0.15])
            target[.tilt] = clamp(touch.x * 26, -13, 13)
            target[.headX] = clamp(touch.x * 40, -20, 20)
            target[.headY] = 8 + sin(clock * 9) * 3
        }
    }

    // MARK: - Behaviours

    private func updatePerformance() {
        guard var current = performance else { return }
        let elapsed = clock - current.start
        let gesture = current.gesture
        while current.nextKey < gesture.keys.count, elapsed >= gesture.keys[current.nextKey].time {
            current.held.merge(gesture.keys[current.nextKey].pose) { _, new in new }
            current.nextKey += 1
        }
        if let time = gesture.sparksAt, elapsed >= time, !current.hasSparked {
            current.hasSparked = true
            throwSparks()
        }
        if let time = gesture.flicksSproutAt, elapsed >= time, !current.hasFlicked {
            current.hasFlicked = true
            sproutVelocity += 520
        }
        performance = elapsed > gesture.length ? nil : current
    }

    private func throwSparks() {
        for index in 0..<12 {
            sparks.append(Spark(
                start: clock,
                angle: -Double.pi * (Double(index) + 0.5) / 12,
                distance: roll(250, 350),
                size: roll(11, 23),
                colorIndex: index % 3
            ))
        }
    }

    private func updateIdleLife(input: ZennyInput) {
        if clock >= nextBlink {
            let sinceLast = clock - blinkStart
            // People sometimes blink twice in a row, but otherwise leave a gap. So does he.
            if sinceLast > 1.5 || sinceLast < 0.5 { blink() }
            nextBlink = clock + (roll(0, 1) < 0.18 ? 0.42 : roll(3, 7))
        }
        guard input.mood == .idle || input.mood == .celebrating, performance == nil else { return }
        if clock >= nextGlance {
            glance = ZennyPoint(x: roll(-1, 1), y: roll(-0.6, 0.5))
            glanceEnds = clock + roll(0.6, 1.6)
            nextGlance = glanceEnds + roll(0.8, 2.6)
            // Eyes tend to blink as they jump somewhere new.
            if abs(glance.x) > 0.55, clock - blinkStart > 1.8 { blink() }
        }
        if input.touch == nil, clock >= nextIdleGesture {
            performIdleGesture()
        }
    }

    private func performIdleGesture() {
        let gestures = ZennyGesture.idle
        let choices = gestures.indices.filter { !recentGestures.contains($0) }
        let pick = choices[Int(roll(0, Double(choices.count) - 0.001))]
        recentGestures = [pick] + recentGestures.prefix(1)
        perform(gestures[pick])
        if clock - blinkStart > 1.8 { blink() }
    }

    private func blink() {
        if clock - blinkStart > 0.3 { blinkStart = clock }
    }

    /// Lids snap shut, rest for an instant, and open about twice as slowly.
    private func blinkClosure() -> Double {
        let t = clock - blinkStart
        if t < 0 || t > 0.29 { return 0 }
        if t < 0.075 { return smooth(t / 0.075) }
        if t < 0.115 { return 1 }
        return 1 - smooth((t - 0.115) / 0.175)
    }

    private func updateBreath(input: ZennyInput, dt: Double) {
        if let breath = input.breath {
            if breath != breathTarget {
                breathTarget = breath
                breathFrom = pose.lungs
                breathStart = clock
            }
            let progress = clamp((clock - breathStart) / max(0.05, breath.duration))
            pose.lungs = breathFrom + (breath.fullness - breathFrom) * smooth(progress)
            return
        }
        breathTarget = nil

        // Unprompted breathing: the out-breath is longer than the in-breath, as it is at rest.
        let isResting = input.mood == .meditating || input.mood == .sleepy
        let period = (isResting ? 7 : 3.8) + 3.5 * clamp(input.stillness)
        breathPhase = (breathPhase + dt / period).truncatingRemainder(dividingBy: 1)
        let wave = breathPhase < 0.42 ? smooth(breathPhase / 0.42) : 1 - smooth((breathPhase - 0.42) / 0.58)
        let target = max(0.1 + wave * 0.8, sighFullness() * 1.1)
        pose.lungs += (target - pose.lungs) * min(1, dt * 8)
    }

    private func sighFullness() -> Double {
        let t = clock - sighStart
        if t <= 0 || t >= 6.1 { return 0 }
        if t < 1.6 { return smooth(t / 1.6) }
        return t < 1.9 ? 1 : 1 - smooth((t - 1.9) / 4.2)
    }

    /// The sprout trails whatever the head does, so it whips a little and then settles.
    private func updateSprout(calm: Double, dt: Double) {
        let breeze = (sin(clock * 1.9) * 3 + sin(clock * 3.1) * 1.4) * max(0.4, calm)
        let tiltSpeed = velocity[ZennyChannel.tilt.rawValue]
        let slideSpeed = velocity[ZennyChannel.headX.rawValue]
        let target = breeze - tiltSpeed * 0.75 - slideSpeed * 0.25
        sproutVelocity += ((target - pose.sproutAngle) * 130 - sproutVelocity * 6) * dt
        pose.sproutAngle = clamp(pose.sproutAngle + sproutVelocity * dt, -42, 42)
        let rising = velocity[ZennyChannel.hop.rawValue] - velocity[ZennyChannel.headY.rawValue] * 0.6
        pose.sproutStretch = clamp(1 + rising * 0.0006, 0.75, 1.3)
    }

    private func updateTouch(_ touch: ZennyPoint?) {
        guard let touch else {
            strokeDistance = 0
            lastTouch = nil
            return
        }
        if let last = lastTouch {
            strokeDistance += hypot(touch.x - last.x, touch.y - last.y)
        }
        lastTouch = touch
    }

    // MARK: - Helpers

    private func roll(_ low: Double, _ high: Double) -> Double {
        Double.random(in: low...high, using: &random)
    }

    private func smooth(_ x: Double) -> Double {
        let c = clamp(x)
        return c * c * (3 - 2 * c)
    }

    private func clamp(_ x: Double, _ low: Double = 0, _ high: Double = 1) -> Double {
        min(high, max(low, x))
    }
}

/// SplitMix64. Repeatable, so tests can replay the same Zenny.
struct SeededGenerator: RandomNumberGenerator, Sendable {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
