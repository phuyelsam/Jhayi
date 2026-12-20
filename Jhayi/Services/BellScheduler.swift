import Foundation
import SwiftUI
import UserNotifications

#if canImport(AlarmKit)
import AlarmKit
#endif

/// Protocol abstracting system-guaranteed end bells (AlarmKit on iOS 26+ + Time-Sensitive Notification fallback).
@MainActor
protocol BellSchedulerProtocol: AnyObject {
    func requestAuthorization() async -> Bool
    func scheduleEndBell(after seconds: TimeInterval, stageTitle: String) async
    func cancelEndBell() async
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct ZenSitAlarmMetadata: AlarmMetadata {
    let stageTitle: String
}
#endif

/// Guarantees the end bell rings even if iOS suspends or terminates Jhayi during a long sit (§1.5).
@MainActor
final class SystemBellScheduler: BellSchedulerProtocol {
    static let notificationIdentifier = "com.jhayi.session.endBell"
    private var activeAlarmID: UUID?

    func requestAuthorization() async -> Bool {
        var grantedAny = false

        // 1. Local Time-Sensitive Notification authorization (works across iOS 18–27)
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]
            )
            grantedAny = granted
        } catch {
            ZenLogger.session.warning("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
        }

        // 2. iOS 26+ AlarmKit authorization (system countdown alarm on Lock Screen & Dynamic Island)
        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            do {
                let state = try await AlarmManager.shared.requestAuthorization()
                if state == .authorized {
                    grantedAny = true
                }
            } catch {
                ZenLogger.session.info("AlarmKit authorization unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
        #endif

        return grantedAny
    }

    func scheduleEndBell(after seconds: TimeInterval, stageTitle: String) async {
        await cancelEndBell()
        guard seconds >= 5 else { return }

        // Prefer AlarmKit on iOS 26+ when authorized; always ensure notification fallback if AlarmKit isn't active
        var scheduledWithAlarmKit = false

        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            if AlarmManager.shared.authorizationState == .authorized {
                do {
                    let id = UUID()
                    let alertPresentation = makeAlertPresentation(stageTitle: stageTitle)
                    let countdownPresentation = AlarmPresentation.Countdown(
                        title: LocalizedStringResource(stringLiteral: stageTitle)
                    )
                    let presentation = AlarmPresentation(
                        alert: alertPresentation,
                        countdown: countdownPresentation
                    )
                    let attributes = AlarmAttributes(
                        presentation: presentation,
                        metadata: ZenSitAlarmMetadata(stageTitle: stageTitle),
                        tintColor: Color("ZenPrimaryAction")
                    )
                    let configuration = AlarmManager.AlarmConfiguration<ZenSitAlarmMetadata>.timer(
                        duration: seconds,
                        attributes: attributes,
                        sound: .named("singing_bowl_bell.caf")
                    )
                    _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
                    activeAlarmID = id
                    scheduledWithAlarmKit = true
                    ZenLogger.session.info("Scheduled AlarmKit end bell in \(Int(seconds), privacy: .public)s")
                } catch {
                    ZenLogger.session.warning("AlarmKit schedule failed, falling back to local notification: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
        #endif

        if !scheduledWithAlarmKit {
            await scheduleLocalNotificationBell(after: seconds, stageTitle: stageTitle)
        }
    }

    func cancelEndBell() async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationIdentifier])

        #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *), let id = activeAlarmID {
            try? AlarmManager.shared.cancel(id: id)
            activeAlarmID = nil
        }
        #endif
    }

    private func scheduleLocalNotificationBell(after seconds: TimeInterval, stageTitle: String) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Sit Complete"
        content.body = "\(stageTitle) — take one unhurried breath and emerge gently."
        content.sound = UNNotificationSound(named: UNNotificationSoundName("singing_bowl_bell.caf"))
        content.interruptionLevel = settings.timeSensitiveSetting == .enabled ? .timeSensitive : .active

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: Self.notificationIdentifier, content: content, trigger: trigger)

        do {
            try await center.add(request)
            ZenLogger.session.info("Scheduled time-sensitive notification end bell in \(Int(seconds), privacy: .public)s")
        } catch {
            ZenLogger.session.error("Failed to schedule end bell notification: \(error.localizedDescription, privacy: .public)")
        }
    }

    #if canImport(AlarmKit) && !targetEnvironment(macCatalyst)
    @available(iOS 26.0, *)
    private func makeAlertPresentation(stageTitle: String) -> AlarmPresentation.Alert {
        let title = LocalizedStringResource(stringLiteral: "\(stageTitle) Complete")
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: title)
        } else {
            let stopBtn = AlarmButton(
                text: LocalizedStringResource("Emerge Gently"),
                textColor: .white,
                systemImageName: "bell.slash"
            )
            return AlarmPresentation.Alert(title: title, stopButton: stopBtn)
        }
    }
    #endif
}
