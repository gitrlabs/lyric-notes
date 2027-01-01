import CloudKit
import CoreData
import Foundation
import SwiftData

/// iCloud sync. SwiftData mirrors the library to the user's private iCloud database; this opens the
/// store, clears up after syncing, and says how it's going in Settings.
@Observable
final class LibrarySync {
    static let shared = LibrarySync()
    static let containerID = "iCloud.com.gitrlabs.LyricNotes"

    private(set) var status = "Checking iCloud…"

    @ObservationIgnored private var context: ModelContext?
    @ObservationIgnored private var pending: Task<Void, Never>?
    @ObservationIgnored private var available = true

    /// The library with iCloud sync, or without it if that can't start: the songs must always open.
    static func makeContainer() throws -> ModelContainer {
        let schema = Schema([Song.self, Setlist.self])
        // Unit tests run inside the app; they must never touch the real library or iCloud.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        }
        do {
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .private(containerID))])
        } catch {
            shared.available = false
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .none)])
        }
    }

    func start(_ context: ModelContext) {
        guard self.context == nil else { return }
        self.context = context
        tidySoon()
        // Posted after every save, here or from iCloud.
        NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LibrarySync.shared.tidySoon() }
        }
        NotificationCenter.default.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main) { note in
            guard let e = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event,
                  e.endDate != nil else { return }
            let ok = e.succeeded
            MainActor.assumeIsolated { LibrarySync.shared.finished(ok: ok) }
        }
        NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LibrarySync.shared.checkAccount() }
        }
        checkAccount()
    }

    private func checkAccount() {
        guard available else { status = "iCloud sync couldn’t start. Your songs are saved on this device."; return }
        Task {
            switch try? await CKContainer(identifier: Self.containerID).accountStatus() {
            case .available: status = "On. Your library syncs to your devices signed in to the same Apple Account."
            case .noAccount: status = "Off. Sign in to iCloud in the Settings app to sync."
            case .restricted: status = "Off. iCloud is restricted on this device."
            default: status = "iCloud isn’t available right now. Changes will sync later."
            }
        }
    }

    private func finished(ok: Bool) {
        if ok { status = "On. Last synced at \(Date.now.formatted(date: .omitted, time: .shortened))." } else { checkAccount() }
    }

    private func tidySoon() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let context else { return }
            Self.tidy(context)
        }
    }

    /// iCloud can't enforce one record per `id`, so two devices can each add the same song (by importing
    /// the same file, say). Keeps the newest copy; every device picks the same one.
    static func tidy(_ context: ModelContext) {
        let songs = (try? context.fetch(FetchDescriptor<Song>())) ?? []
        for s in songs where s.uid.isEmpty { s.uid = UUID().uuidString }
        removeCopies(songs, context, id: \.id) { ($0.updated, $0.uid) > ($1.updated, $1.uid) }
        let sets = (try? context.fetch(FetchDescriptor<Setlist>())) ?? []
        for s in sets where s.uid.isEmpty { s.uid = UUID().uuidString }
        removeCopies(sets, context, id: \.id) { ($0.updated, $0.uid) > ($1.updated, $1.uid) }
        if context.hasChanges { try? context.save() }
    }

    private static func removeCopies<T: PersistentModel>(_ items: [T], _ context: ModelContext, id: (T) -> String, newer: (T, T) -> Bool) {
        for (key, copies) in Dictionary(grouping: items, by: id) where copies.count > 1 && !key.isEmpty {
            copies.sorted(by: newer).dropFirst().forEach { context.delete($0) }
        }
    }
}
