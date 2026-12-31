import GitrKit
import SwiftUI
import SwiftData

/// Shows the current screen (home, a setlist, or a song) and the dialogs that open over it.
struct ContentView: View {
    @State private var router = Router()

    var body: some View {

        Group {
            switch router.screen {
            case .home: HomeView()
            case .set(let id): SetView(setId: id)
            case .song: SongView()
            }
        }
        .environment(router)
        .background(Theme.background.ignoresSafeArea())
        // Full screen rather than sheets: on iPad (iOS 17) a sheet's opening layout can loop forever
        // (seen with the editor's text fields and with Settings), freezing the app. Use dialogCover().
        .fullScreenCover(item: $router.editing) { req in
            EditorView(request: req).environment(router)
                .background(Theme.background.ignoresSafeArea())
        }
        .fullScreenCover(item: $router.editingSet) { req in
            SetDialog(request: req).environment(router).dialogCover()
        }
        .fullScreenCover(isPresented: $router.showClassics) {
            ClassicsView().environment(router).dialogCover()
        }
        .fullScreenCover(isPresented: $router.showSettings) {
            SettingsView().dialogCover()
        }
    }
}
