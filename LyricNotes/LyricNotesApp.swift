import GitrKit
import SwiftUI
import SwiftData

@main
struct LyricNotesApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Song.self,
            Setlist.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    @State private var prefs = Prefs.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(prefs)
                // Dark stage mode is the default; Settings switches to Daylight.
                .preferredColorScheme(prefs.colorScheme)
                .tint(Theme.accent)
                // Listen for MIDI foot pedals from launch, so they work as soon as the song screen opens.
                .task { MIDIPedals.shared.start() }
        }
        .modelContainer(sharedModelContainer)
    }
}
