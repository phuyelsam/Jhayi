import CoreHaptics
import Foundation
import UIKit

/// CoreHaptics breathing rhythm engine with reused UIKit haptic generators (zero per-tap allocations).
@MainActor
final class HapticBreathEngine {
    var isEnabled: Bool = true

    private var engine: CHHapticEngine?
    private var activePlayer: CHHapticAdvancedPatternPlayer?
    private var supportsHaptics: Bool = false

    // Reused UIKit feedback generators (prepared once, never recreated per tap — §7)
    private let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    init() {
        prepareEngine()
        prepareGenerators()
    }

    func prepareGenerators() {
        softImpact.prepare()
        lightImpact.prepare()
        selectionFeedback.prepare()
        notificationFeedback.prepare()
    }

    private nonisolated static func attachNonIsolatedHandlers(
        to hapticEngine: CHHapticEngine,
        onReset: @escaping @Sendable () -> Void
    ) {
        hapticEngine.stoppedHandler = { _ in }
        hapticEngine.resetHandler = { onReset() }
    }

    func prepareEngine() {
        supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        guard supportsHaptics else { return }
        do {
            let hapticEngine = try CHHapticEngine()
            hapticEngine.playsHapticsOnly = true
            Self.attachNonIsolatedHandlers(to: hapticEngine) { [weak self] in
                Task { @MainActor in
                    try? self?.engine?.start()
                }
            }
            try hapticEngine.start()
            engine = hapticEngine
        } catch {
            supportsHaptics = false
        }
    }

    /// Plays a gentle continuous tactile breath ramp synced to the current breath phase.
    func playBreathPhase(isInhale: Bool, isHold: Bool, duration: TimeInterval) {
        guard isEnabled else { return }

        guard supportsHaptics, let engine else {
            if isHold || !isInhale {
                softImpact.impactOccurred(intensity: isHold ? 0.35 : 0.40)
                softImpact.prepare()
            } else {
                lightImpact.impactOccurred(intensity: 0.55)
                lightImpact.prepare()
            }
            return
        }

        do {
            try activePlayer?.stop(atTime: CHHapticTimeImmediate)
            try engine.start()

            let clampedDuration = max(0.6, min(duration, 8.0))
            if isHold {
                let pulse = CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.28),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)
                    ],
                    relativeTime: 0
                )
                let pattern = try CHHapticPattern(events: [pulse], parameters: [])
                let player = try engine.makeAdvancedPlayer(with: pattern)
                activePlayer = player
                try player.start(atTime: CHHapticTimeImmediate)
                return
            }

            let continuous = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.55),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: isInhale ? 0.35 : 0.18)
                ],
                relativeTime: 0,
                duration: clampedDuration
            )

            let startVal: Float = isInhale ? 0.12 : 0.62
            let endVal: Float = isInhale ? 0.68 : 0.08
            let curve = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: startVal),
                    CHHapticParameterCurve.ControlPoint(relativeTime: clampedDuration, value: endVal)
                ],
                relativeTime: 0
            )

            let pattern = try CHHapticPattern(events: [continuous], parameterCurves: [curve])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            activePlayer = player
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // Fallback silently
        }
    }

    func playNotingTap() {
        guard isEnabled else { return }
        softImpact.impactOccurred(intensity: 0.65)
        softImpact.prepare()
    }

    func playButtonTap() {
        guard isEnabled else { return }
        lightImpact.impactOccurred(intensity: 0.65)
        lightImpact.prepare()
    }

    func playSelectionTick() {
        guard isEnabled else { return }
        selectionFeedback.selectionChanged()
        selectionFeedback.prepare()
    }

    func playGentleCompletion() {
        guard isEnabled else { return }
        notificationFeedback.notificationOccurred(.success)
        notificationFeedback.prepare()
    }

    func stop() {
        try? activePlayer?.stop(atTime: CHHapticTimeImmediate)
        activePlayer = nil
    }
}
