import SwiftData
import SwiftUI

struct PersistentStoreBootstrap {
    let container: ModelContainer
    let recoveryNotice: String?

    static func makeContainer(arguments: [String] = ProcessInfo.processInfo.arguments) -> PersistentStoreBootstrap {
        let schema = Schema(versionedSchema: ZenSchemaV1.self)

        // UI-test clean state uses isolated in-memory storage explicitly
        if arguments.contains("-ZPCleanState") {
            let memConfig = ModelConfiguration("ZenPathCleanTest", schema: schema, isStoredInMemoryOnly: true)
            if let container = try? ModelContainer(for: schema, migrationPlan: ZenMigrationPlan.self, configurations: [memConfig]) {
                return PersistentStoreBootstrap(container: container, recoveryNotice: nil)
            }
        }

        let storeName = "ZenPath"
        let config = ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: false)

        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: ZenMigrationPlan.self,
                configurations: [config]
            )
            return PersistentStoreBootstrap(container: container, recoveryNotice: nil)
        } catch {
            ZenLogger.persistence.error("Primary SwiftData store failed to open: \(error.localizedDescription, privacy: .public)")
            let backupNote = quarantineCorruptStoreFiles(storeName: storeName)

            do {
                let freshConfig = ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: false)
                let freshContainer = try ModelContainer(
                    for: schema,
                    migrationPlan: ZenMigrationPlan.self,
                    configurations: [freshConfig]
                )
                return PersistentStoreBootstrap(
                    container: freshContainer,
                    recoveryNotice: "Your previous practice database could not be opened after an update and was moved to a recovery backup\(backupNote). A fresh database has been created so your new sits save safely."
                )
            } catch {
                ZenLogger.persistence.fault("Fresh persistent store also failed: \(error.localizedDescription, privacy: .public)")
                // Last resort: temporary store on disk inside Application Support with an explicit user warning (never silent!)
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("ZenPathEmergency_\(UUID().uuidString).store")
                let emergencyConfig = ModelConfiguration(schema: schema, url: tempURL)
                if let emergency = try? ModelContainer(for: schema, configurations: [emergencyConfig]) {
                    return PersistentStoreBootstrap(
                        container: emergency,
                        recoveryNotice: "ZenPath encountered a storage error and is running in temporary recovery storage. Please export your journal in Profile and restart the app."
                    )
                }
                let inMemoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                let inMemory = try! ModelContainer(for: schema, configurations: [inMemoryConfig])
                return PersistentStoreBootstrap(
                    container: inMemory,
                    recoveryNotice: "ZenPath could not access persistent storage on this device. Sits recorded in this session may not persist until storage space is freed."
                )
            }
        }
    }

    private static func quarantineCorruptStoreFiles(storeName: String) -> String {
        let fm = FileManager.default
        guard let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return ""
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupDir = appSupport.appendingPathComponent("ZenPathBackups/\(stamp)", isDirectory: true)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        var movedAny = false
        if let items = try? fm.contentsOfDirectory(at: appSupport, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.hasPrefix(storeName) || item.lastPathComponent.hasPrefix("default.store") {
                let dest = backupDir.appendingPathComponent(item.lastPathComponent)
                if (try? fm.moveItem(at: item, to: dest)) != nil {
                    movedAny = true
                }
            }
        }
        return movedAny ? " (\(backupDir.lastPathComponent))" : ""
    }
}

@main
struct ZenPathApp: App {
    private let bootstrap: PersistentStoreBootstrap

    init() {
        self.bootstrap = PersistentStoreBootstrap.makeContainer()
        ZenMetricsManager.shared.start()
        #if DEBUG
        let ctx = ModelContext(bootstrap.container)
        ZenGameEngine.seedDemoDataIfRequested(context: ctx)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(storageRecoveryNotice: bootstrap.recoveryNotice)
        }
        .modelContainer(bootstrap.container)
    }
}
