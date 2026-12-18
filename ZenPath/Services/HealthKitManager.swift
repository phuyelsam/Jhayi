import Foundation
import HealthKit
import Observation

/// Protocol allowing deterministic truthfulness tests for Apple Health intervals & deletions.
@MainActor
protocol HealthStoreProtocol: AnyObject {
    var isAvailable: Bool { get }
    var isAuthorized: Bool { get }
    var lastStatusMessage: String { get }

    func refreshAuthorizationStatus()
    func requestAuthorization() async -> Bool
    func saveMindfulIntervals(_ intervals: [DateInterval]) async -> [String]
    func deleteMindfulSamples(ids: [String]) async
    func saveStateOfMind(valence: Double, labels: [HKStateOfMind.Label], date: Date) async -> Bool
}

/// Write-only Apple Health integration:
/// - Requests ZERO HealthKit read permissions (Guideline 5.1.1(iii) data minimization)
/// - Writes exact active sit intervals (never inflated durations, Guideline 5.1.3(ii))
/// - Returns sample UUIDs so deleting a sit also deletes its Apple Health sample
/// - Supports optional iOS 18+ HKStateOfMind check-in after sits
@MainActor
@Observable
final class HealthKitManager: HealthStoreProtocol {
    private let healthStore = HKHealthStore()

    private(set) var isAvailable: Bool = HKHealthStore.isHealthDataAvailable()
    private(set) var isAuthorized: Bool = false
    private(set) var lastStatusMessage: String = "Log completed sits as Mindful Minutes in Apple Health."

    init() {
        refreshAuthorizationStatus()
    }

    func refreshAuthorizationStatus() {
        isAvailable = HKHealthStore.isHealthDataAvailable()
        guard isAvailable,
              let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession) else {
            isAuthorized = false
            lastStatusMessage = "Apple Health isn’t available on this device."
            return
        }

        let status = healthStore.authorizationStatus(for: mindfulType)
        switch status {
        case .sharingAuthorized:
            isAuthorized = true
            lastStatusMessage = "Connected — completed sits log accurately to Mindful Minutes."
        case .sharingDenied:
            isAuthorized = false
            lastStatusMessage = "Permission off — enable Mindful Minutes in the Health app or Settings."
        case .notDetermined:
            isAuthorized = false
            lastStatusMessage = "Off — turn on to save your exact sit intervals to Apple Health."
        @unknown default:
            isAuthorized = false
        }
    }

    func requestAuthorization() async -> Bool {
        guard isAvailable else {
            isAuthorized = false
            lastStatusMessage = "Apple Health isn’t available right now. You can turn this on later in Settings."
            return false
        }

        guard let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession) else {
            return false
        }

        var shareTypes: Set<HKSampleType> = [mindfulType]
        let stateOfMindType = HKObjectType.stateOfMindType()
        shareTypes.insert(stateOfMindType)

        do {
            // Strictly write-only (read: []) — ZenPath never reads personal HealthKit records!
            try await healthStore.requestAuthorization(toShare: shareTypes, read: [])
            refreshAuthorizationStatus()
            return isAuthorized
        } catch {
            ZenLogger.health.error("HealthKit authorization failed: \(error.localizedDescription, privacy: .public)")
            isAuthorized = false
            lastStatusMessage = "Apple Health isn’t available right now. You can turn this on later in Settings."
            return false
        }
    }

    /// Saves exact active intervals (excluding pauses) as Mindful Session samples.
    /// Returns the saved sample UUID strings so they can be deleted cleanly if the user removes the sit.
    func saveMindfulIntervals(_ intervals: [DateInterval]) async -> [String] {
        refreshAuthorizationStatus()
        guard isAvailable, isAuthorized else { return [] }
        guard let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return [] }

        let validIntervals = intervals.filter { $0.duration >= 1.0 }
        guard !validIntervals.isEmpty else { return [] }

        let samples: [HKCategorySample] = validIntervals.map { interval in
            HKCategorySample(
                type: mindfulType,
                value: HKCategoryValue.notApplicable.rawValue,
                start: interval.start,
                end: interval.end
            )
        }

        do {
            try await healthStore.save(samples)
            let ids = samples.map { $0.uuid.uuidString }
            ZenLogger.health.info("Saved \(ids.count, privacy: .public) truthful Mindful Session sample(s)")
            return ids
        } catch {
            ZenLogger.health.error("Failed to save Mindful Session samples: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Removes previously saved Apple Health samples when the user deletes a sit or clears their data.
    func deleteMindfulSamples(ids: [String]) async {
        guard isAvailable, !ids.isEmpty else { return }
        guard let mindfulType = HKObjectType.categoryType(forIdentifier: .mindfulSession) else { return }
        let uuids = Set(ids.compactMap(UUID.init(uuidString:)))
        guard !uuids.isEmpty else { return }

        let predicate = HKQuery.predicateForObjects(with: uuids)
        do {
            try await healthStore.deleteObjects(of: mindfulType, predicate: predicate)
            ZenLogger.health.info("Deleted \(uuids.count, privacy: .public) Mindful Session sample(s) from Apple Health")
        } catch {
            ZenLogger.health.warning("Could not delete HealthKit samples: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Saves an optional post-sit HKStateOfMind entry (iOS 18+).
    @discardableResult
    func saveStateOfMind(valence: Double, labels: [HKStateOfMind.Label], date: Date) async -> Bool {
        guard isAvailable else { return false }
        let stateType = HKObjectType.stateOfMindType()
        guard healthStore.authorizationStatus(for: stateType) == .sharingAuthorized else { return false }

        let clampedValence = max(-1.0, min(1.0, valence))
        let sample = HKStateOfMind(
            date: date,
            kind: .momentaryEmotion,
            valence: clampedValence,
            labels: labels,
            associations: [.selfCare]
        )

        do {
            try await healthStore.save(sample)
            return true
        } catch {
            ZenLogger.health.warning("Failed to save State of Mind sample: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
