import SwiftData
import SwiftUI

struct PersistentStoreBootstrap {
    let container: ModelContainer?
    let recoveryNotice: String?

    static func makeContainer(arguments: [String] = ProcessInfo.processInfo.arguments) -> PersistentStoreBootstrap {
        let schema = Schema(versionedSchema: ZenSchemaV1.self)

        // UI-test clean state uses isolated in-memory storage explicitly
        if arguments.contains("-ZPCleanState") {
            let memConfig = ModelConfiguration("JhayiCleanTest", schema: schema, isStoredInMemoryOnly: true)
            if let container = try? ModelContainer(for: schema, migrationPlan: ZenMigrationPlan.self, configurations: [memConfig]) {
                return PersistentStoreBootstrap(container: container, recoveryNotice: nil)
            }
        }

        let storeName = "Jhayi"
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
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("JhayiEmergency_\(UUID().uuidString).store")
                let emergencyConfig = ModelConfiguration(schema: schema, url: tempURL)
                if let emergency = try? ModelContainer(for: schema, configurations: [emergencyConfig]) {
                    return PersistentStoreBootstrap(
                        container: emergency,
                        recoveryNotice: "Jhayi encountered a storage error and is running in temporary recovery storage. Please export your journal in Profile and restart the app."
                    )
                }
                let inMemoryConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                if let inMemory = try? ModelContainer(for: schema, configurations: [inMemoryConfig]) {
                    return PersistentStoreBootstrap(
                        container: inMemory,
                        recoveryNotice: "Jhayi could not access persistent storage on this device. Sits recorded in this session may not persist until storage space is freed."
                    )
                }
                ZenLogger.persistence.fault("In-memory SwiftData fallback also failed.")
                return PersistentStoreBootstrap(
                    container: nil,
                    recoveryNotice: "Jhayi could not initialize storage on this device. Please free some storage space in iOS Settings and reopen the app."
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
        let backupDir = appSupport.appendingPathComponent("JhayiBackups/\(stamp)", isDirectory: true)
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
struct JhayiApp: App {
    private let bootstrap: PersistentStoreBootstrap

    init() {
        self.bootstrap = PersistentStoreBootstrap.makeContainer()
        ZenMetricsManager.shared.start()
        if let ink = UIColor(named: "ZenInkPrimary") {
            UINavigationBar.appearance().largeTitleTextAttributes = [.foregroundColor: ink]
            UINavigationBar.appearance().titleTextAttributes = [.foregroundColor: ink]
        }
        #if DEBUG
        if let container = bootstrap.container {
            let ctx = ModelContext(container)
            ZenGameEngine.seedDemoDataIfRequested(context: ctx)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if let container = bootstrap.container {
                RootTabView(storageRecoveryNotice: bootstrap.recoveryNotice)
                    .modelContainer(container)
            } else {
                StorageUnavailableView(message: bootstrap.recoveryNotice)
            }
        }
    }
}

private struct StorageUnavailableView: View {
    let message: String?

    var body: some View {
        ZStack {
            ZenTheme.parchmentBg.ignoresSafeArea()
            VStack(spacing: 16) {
                ZennyMascotView(mood: .idle, size: 96)
                Text("Storage Temporarily Unavailable")
                    .font(ZenTheme.font(.title3, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .multilineTextAlignment(.center)
                Text(message ?? "Jhayi could not open local storage. Please free some device storage and reopen the app.")
                    .font(ZenTheme.font(.body, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: 480)
        }
    }
}
