import Foundation
import MetricKit
import OSLog

enum ZenLogger {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.zenpath.mindfulness"

    static let audio = Logger(subsystem: subsystem, category: "audio")
    static let speech = Logger(subsystem: subsystem, category: "speech")
    static let session = Logger(subsystem: subsystem, category: "session")
    static let persistence = Logger(subsystem: subsystem, category: "persistence")
    static let health = Logger(subsystem: subsystem, category: "health")
    static let metrics = Logger(subsystem: subsystem, category: "metrics")
}

/// On-device MetricKit diagnostic subscriber for hang, crash, and energy reports.
/// Collects zero user PII and sends nothing to third-party analytics servers.
final class ZenMetricsManager: NSObject, MXMetricManagerSubscriber, Sendable {
    static let shared = ZenMetricsManager()

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        ZenLogger.metrics.info("Received \(payloads.count, privacy: .public) MetricKit metric payload(s)")
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        ZenLogger.metrics.warning("Received \(payloads.count, privacy: .public) MetricKit diagnostic payload(s)")
    }
}
