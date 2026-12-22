import Foundation

/// What Zenny is doing overall. Moment-to-moment life (blinks, glances, sway) is layered on top by `ZennyMotion`.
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

/// Everything the view knows this frame that Zenny can respond to.
struct ZennyInput: Equatable, Sendable {
    var mood: ZennyMood = .idle
    /// Overrides whether the eyes are open. `nil` follows the mood.
    var eyesOpen: Bool?
    var breath: ZennyBreath?
    /// Deeper stages move less and more slowly. 0 is lively, 1 is almost still.
    var stillness: Double = 0
    /// Finger position relative to the middle of the face, in head-widths. `nil` when nobody is touching.
    var touch: ZennyPoint?
    /// Local hour, used for morning brightness and late-night drowsiness.
    var hour: Int = 12
}

struct ZennyPoint: Equatable, Sendable {
    var x: Double
    var y: Double
}

/// One frame of Zenny, in the 768-point space of the artwork. Angles are degrees.
struct ZennyPose: Equatable, Sendable {
    var lungs: Double = 0.3
    var headX: Double = 0
    var headY: Double = 0
    var headTilt: Double = 0
    var gazeX: Double = 0
    var gazeY: Double = 0
    /// 1 is open, 0 is closed.
    var eyeOpen: Double = 1
    /// Closed eyes: 0 rests downward (calm), 1 arches upward (delighted).
    var eyeJoy: Double = 0
    var smile: Double = 0.4
    var blush: Double = 0
    var browLift: Double = 0
    var sproutAngle: Double = 0
    var sproutStretch: Double = 1
    var sway: Double = 0
}

/// Damped spring advanced in small fixed steps, so motion looks the same at any frame rate.
struct ZennySpring: Sendable {
    var value: Double
    var velocity: Double = 0
    let stiffness: Double
    let damping: Double

    mutating func advance(to target: Double, dt: Double) {
        velocity += ((target - value) * stiffness - velocity * damping) * dt
        value += velocity * dt
    }
}

/// Zenny's inner life. Give it the time and what is happening, and it returns a pose.
///
/// Small independent behaviours overlap (breath, blinks, glances, head sway, a springy sprout), with irregular
/// timing, so he never visibly loops. The class has no UI dependency, which keeps it testable.
final class ZennyMotion {
    private static let step = 1.0 / 120.0

    private var random: SeededGenerator
    private var clock: Double = 0
    private var lastTime: Double?

    private var gazeX = ZennySpring(value: 0, stiffness: 170, damping: 24)
    private var gazeY = ZennySpring(value: 0, stiffness: 170, damping: 24)
    private var headX = ZennySpring(value: 0, stiffness: 42, damping: 12)
    private var headY = ZennySpring(value: 0, stiffness: 42, damping: 12)
    private var headTilt = ZennySpring(value: 0, stiffness: 30, damping: 9)
    private var sprout = ZennySpring(value: 0, stiffness: 95, damping: 5.2)
    private var sproutStretch = ZennySpring(value: 1, stiffness: 240, damping: 13)
    private var lids = ZennySpring(value: 1, stiffness: 9, damping: 6)
    private var joy = ZennySpring(value: 0, stiffness: 40, damping: 12.6)
    private var smile = ZennySpring(value: 0.4, stiffness: 40, damping: 12.6)
    private var blush = ZennySpring(value: 0, stiffness: 14, damping: 7.5)
    private var brow = ZennySpring(value: 0, stiffness: 60, damping: 15)

    private var breathPhase = 0.0
    private var lungs = 0.2
    private var breathTarget: ZennyBreath?
    private var breathFrom = 0.2
    private var breathStart = 0.0

    private var nextBlink = 1.6
    private var blinkStart = -10.0
    private var nextGlance = 2.8
    private var glance = ZennyPoint(x: 0, y: 0)
    private var glanceEnds = 0.0
    private var nextStretch: Double
    private var stretchStart = -100.0
    private var bowStart = -100.0
    private var sighStart = -100.0
    private var delightEnds = 0.0
    private var strokeDistance = 0.0
    private var lastTouch: ZennyPoint?

    init(seed: UInt64 = .random(in: 1...UInt64.max)) {
        random = SeededGenerator(state: seed)
        nextStretch = 0
        nextStretch = roll(24, 48)
    }

    // MARK: - Moments

    /// Looks up with a small smile when a screen appears. In the morning he stretches as well.
    func greet(hour: Int) {
        glance = ZennyPoint(x: 0, y: -0.55)
        glanceEnds = clock + 1.5
        nextGlance = clock + 3.5
        delightEnds = clock + 1.9
        if (5..<10).contains(hour) { stretchStart = clock + 0.5 }
    }

    /// A tap: the sprout springs, he blinks and is pleased.
    func tap() {
        sprout.velocity += random.next() % 2 == 0 ? 190 : -190
        sproutStretch.velocity -= 4.5
        headY.velocity += 34
        blinkStart = clock
        delightEnds = clock + 1.6
    }

    /// A slow bow, used when a sit ends.
    func bow() { bowStart = clock }

    /// One deeper, softer breath out, used when the sitter whispers that something is difficult.
    func sigh() { sighStart = clock }

    /// A quick look down at the controls when the sitter changes something there.
    func noticeChange() {
        glance = ZennyPoint(x: 0.25, y: 0.85)
        glanceEnds = clock + 1.1
        nextGlance = clock + 3
    }

    // MARK: - Frame

    func pose(at time: TimeInterval, input: ZennyInput) -> ZennyPose {
        // After a pause (app in background) carry on from here instead of racing to catch up.
        let elapsed = min(0.1, max(0, time - (lastTime ?? time)))
        if lastTime == nil {
            // Appear already settled in the mood, rather than closing or opening his eyes on arrival.
            lids.value = restingEyeOpenness(input)
        }
        lastTime = time
        let steps = Int((elapsed / Self.step).rounded(.up))
        for _ in 0..<steps {
            advance(input: input, dt: elapsed / Double(steps))
        }
        return currentPose(input: input)
    }

    private func advance(input: ZennyInput, dt: Double) {
        clock += dt
        let calm = 1 - 0.8 * clamp(input.stillness)
        let awake = input.eyesOpen ?? (input.mood != .meditating)
        let drowsy = isDrowsy(input)

        updateTouch(input.touch)
        let isStroked = input.touch != nil && strokeDistance > 0.9
        let isDelighted = clock < delightEnds || isStroked

        updateBreath(input: input, dt: dt)
        if awake { updateIdleActs(drowsy: drowsy) }

        // Eyes
        var look = clock < glanceEnds ? glance : ZennyPoint(x: 0, y: 0)
        if let touch = input.touch {
            look = ZennyPoint(x: clamp(touch.x * 1.6, -1, 1), y: clamp(touch.y * 1.6, -1, 1))
        }
        gazeX.advance(to: awake ? look.x : 0, dt: dt)
        gazeY.advance(to: awake ? look.y : 0, dt: dt)

        lids.advance(to: isStroked ? 0 : restingEyeOpenness(input), dt: dt)
        joy.advance(to: input.mood == .celebrating || isStroked ? 1 : 0, dt: dt)
        smile.advance(to: isDelighted || input.mood == .celebrating ? 1 : (awake ? 0.4 : 0.28), dt: dt)
        blush.advance(to: isStroked ? 1 : (input.mood == .celebrating ? 0.6 : 0), dt: dt)
        brow.advance(to: awake ? clamp(-look.y, 0, 1) * 0.8 + (isDelighted ? 0.4 : 0) : 0, dt: dt)

        // Head: leads with the gaze, drifts on two unrelated slow waves, and bows or stretches on cue.
        let bow = envelope(since: bowStart, rise: 1.5, hold: 0.7, fall: 1.9)
        let stretch = envelope(since: stretchStart, rise: 1.3, hold: 0.8, fall: 1.4)
        let drift = sin(clock * 0.43) + 0.6 * sin(clock * 0.71 + 1.3)
        let wave = awake ? 1.0 : 0.55
        let leaning = input.touch == nil ? 1.0 : 1.7
        headX.advance(to: gazeX.value * 7 * leaning + drift * 1.4 * wave * calm, dt: dt)
        headY.advance(to: gazeY.value * 5 * leaning + bow * 30 - stretch * 9 + (drowsy ? 5 : 0), dt: dt)
        headTilt.advance(
            to: gazeX.value * 2.6 * leaning + drift * 0.8 * wave * calm + stretch * 6.5 + (drowsy ? sin(clock * 0.31) * 2.2 : 0),
            dt: dt
        )

        // The sprout trails whatever the head does, so it whips a little and then settles.
        let breeze = (sin(clock * 0.9) * 1.7 + sin(clock * 1.57 + 0.8) * 1.1) * calm
        let drag = -headTilt.velocity * 0.34 - headX.velocity * 0.11
        sprout.advance(to: breeze + drag, dt: dt)
        sproutStretch.advance(to: 1 + (lungs - 0.4) * 0.05, dt: dt)
    }

    private func currentPose(input: ZennyInput) -> ZennyPose {
        let blink = blinkClosure()
        let bow = envelope(since: bowStart, rise: 1.5, hold: 0.7, fall: 1.9)
        return ZennyPose(
            lungs: clamp(lungs, 0, 1.15),
            headX: headX.value,
            headY: headY.value,
            headTilt: headTilt.value,
            gazeX: clamp(gazeX.value, -1, 1),
            gazeY: clamp(gazeY.value, -1, 1),
            eyeOpen: clamp(lids.value * (1 - blink) * (1 - bow)),
            eyeJoy: clamp(joy.value),
            smile: clamp(smile.value),
            blush: clamp(blush.value),
            browLift: clamp(brow.value),
            sproutAngle: clamp(sprout.value, -26, 26),
            sproutStretch: clamp(sproutStretch.value, 0.8, 1.2),
            sway: sin(clock * 0.37) * 0.5 * (1 - 0.8 * clamp(input.stillness))
        )
    }

    // MARK: - Behaviours

    private func isDrowsy(_ input: ZennyInput) -> Bool {
        let awake = input.eyesOpen ?? (input.mood != .meditating)
        return input.mood == .sleepy || (awake && input.eyesOpen == nil && (input.hour >= 22 || input.hour < 5))
    }

    private func restingEyeOpenness(_ input: ZennyInput) -> Double {
        guard input.eyesOpen ?? (input.mood != .meditating) else { return 0 }
        if input.mood == .celebrating { return 0 }
        return isDrowsy(input) ? 0.45 : 1
    }

    private func updateBreath(input: ZennyInput, dt: Double) {
        if let breath = input.breath {
            if breath != breathTarget {
                breathTarget = breath
                breathFrom = lungs
                breathStart = clock
            }
            let progress = clamp((clock - breathStart) / max(0.05, breath.duration))
            lungs = breathFrom + (breath.fullness - breathFrom) * smooth(progress)
            return
        }
        breathTarget = nil

        // Unprompted breathing: the out-breath is longer than the in-breath, as it is at rest.
        let resting = input.mood == .meditating || input.mood == .sleepy
        let period = (resting ? 7.5 : 5) + 3.5 * clamp(input.stillness)
        breathPhase = (breathPhase + dt / period).truncatingRemainder(dividingBy: 1)
        let wave = breathPhase < 0.4 ? smooth(breathPhase / 0.4) : 1 - smooth((breathPhase - 0.4) / 0.6)
        let sigh = envelope(since: sighStart, rise: 1.6, hold: 0.3, fall: 4.2)
        let target = max(0.12 + wave * 0.68, sigh * 1.1)
        // Ease back in after following an outside breath, rather than jumping.
        lungs += (target - lungs) * min(1, dt * 5)
    }

    private func updateIdleActs(drowsy: Bool) {
        if clock >= nextBlink {
            blinkStart = clock
            // People sometimes blink twice in a row. So does he.
            nextBlink = clock + (roll(0, 1) < 0.16 ? 0.34 : roll(2.2, 6.4) * (drowsy ? 0.7 : 1))
        }
        if clock >= nextGlance {
            glance = ZennyPoint(x: roll(-0.8, 0.8), y: roll(-0.4, 0.35))
            glanceEnds = clock + roll(0.7, 1.9)
            nextGlance = glanceEnds + roll(2.5, 7)
        }
        if clock >= nextStretch {
            stretchStart = clock
            nextStretch = clock + roll(28, 60)
        }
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

    /// 0 when open, 1 at the middle of a blink. Closing is faster than opening.
    private func blinkClosure() -> Double {
        let t = clock - blinkStart
        if t < 0 || t > 0.26 { return 0 }
        return t < 0.09 ? smooth(t / 0.09) : 1 - smooth((t - 0.09) / 0.17)
    }

    private func envelope(since start: Double, rise: Double, hold: Double, fall: Double) -> Double {
        let t = clock - start
        if t <= 0 || t >= rise + hold + fall { return 0 }
        if t < rise { return smooth(t / rise) }
        if t < rise + hold { return 1 }
        return 1 - smooth((t - rise - hold) / fall)
    }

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
