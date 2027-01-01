import GitrKit
import SwiftUI
import SwiftData

/// Song tile sizes.
struct TileSize {
    let min: CGFloat, height: CGFloat, font: CGFloat
    static let all = [
        TileSize(min: 150, height: 84, font: 19.2), TileSize(min: 210, height: 110, font: 24),
        TileSize(min: 280, height: 140, font: 30.4), TileSize(min: 360, height: 180, font: 38.4),
    ]
}

/// User preferences, saved in UserDefaults.
@Observable
final class Prefs {
    static let shared = Prefs()
    @ObservationIgnored private let d = UserDefaults.standard

    /// "dark" (stage) or "light" (daylight).
    var theme: String { didSet { d.set(theme, forKey: "prefs.theme") } }
    /// Song button size, 1–4.
    var tile: Int { didSet { d.set(tile, forKey: "prefs.tile") } }
    /// Lyrics text size, 1–5. (Before 2027 this was a free scale, `prefs.scale`; that value is ignored.)
    var textSize: Int { didSet { d.set(textSize, forKey: "prefs.textSize") } }
    /// How bold the lyrics are (`TextWeight` raw value).
    var weight: TextWeight { didSet { d.set(weight.rawValue, forKey: "prefs.weight") } }
    /// "songs" or "sets".
    var tab: String { didSet { d.set(tab, forKey: "prefs.tab") } }
    /// "across" or "down".
    var flow: String { didSet { d.set(flow, forKey: "prefs.flow") } }
    var numbers: Bool { didSet { d.set(numbers, forKey: "prefs.numbers") } }
    /// Show chord names above the words.
    var showChords: Bool { didSet { d.set(showChords, forKey: "prefs.showChords") } }
    /// How the Songs tab is ordered (`SongSort` raw value).
    var songSort: String { didSet { d.set(songSort, forKey: "prefs.songSort") } }

    init() {
        let d = UserDefaults.standard
        theme = d.string(forKey: "prefs.theme") ?? "dark"
        tile = d.object(forKey: "prefs.tile") as? Int ?? 2
        textSize = TextSize.clamped(d.object(forKey: "prefs.textSize") as? Int ?? TextSize.standard)
        weight = (d.object(forKey: "prefs.weight") as? Int).flatMap(TextWeight.init) ?? .bold
        tab = d.string(forKey: "prefs.tab") ?? "songs"
        flow = d.string(forKey: "prefs.flow") ?? "across"
        numbers = d.object(forKey: "prefs.numbers") as? Bool ?? true
        showChords = d.object(forKey: "prefs.showChords") as? Bool ?? true
        songSort = d.string(forKey: "prefs.songSort") ?? SongSort.title.rawValue
    }

    var scale: Double { TextSize.scale(textSize) }

    /// One size up or down, stopping at the smallest and largest.
    func stepTextSize(_ d: Int) { textSize = TextSize.clamped(textSize + d) }

    var tileSize: TileSize { TileSize.all[min(3, max(0, tile - 1))] }
    var sort: SongSort { SongSort(rawValue: songSort) ?? .title }
    var colorScheme: ColorScheme { theme == "light" ? .light : .dark }
}

/// Which screen is showing and what's open over it. StageNotes swaps whole views
/// (home, set, song) rather than pushing a navigation stack, and so does the app.
@Observable
final class Router {
    enum Screen: Equatable { case home, set(String), song }

    struct Nav {
        var list: [String] = []
        var fromSet = false
        var setId: String?
    }

    struct EditRequest: Identifiable { let id = UUID(); let songId: String? }
    struct SetRequest: Identifiable { let id = UUID(); let setId: String? }

    var screen: Screen = .home
    var nav = Nav()
    var currentId: String?
    var editing: EditRequest?
    var editingSet: SetRequest?
    var showSettings = false
    var showClassics = false

    func openSong(_ id: String, nav: Nav) {
        currentId = id
        self.nav = nav
        screen = .song
    }

    func openSet(_ id: String) { screen = .set(id) }
    func showHome() { screen = .home }

    func goBack() {
        if nav.fromSet, let id = nav.setId { screen = .set(id) } else { screen = .home }
    }
}

/// Saving and deleting.
extension ModelContext {
    @discardableResult
    func saveSong(text: String, existing: Song?) -> Song {
        if let existing {
            existing.setText(text)
            try? save()
            return existing
        }
        let song = Song(text: text)
        insert(song)
        try? save()
        return song
    }

    /// Deletes a song and removes it from every setlist.
    func deleteSong(_ song: Song) {
        let id = song.id
        for st in (try? fetch(FetchDescriptor<Setlist>())) ?? [] where st.songIds.contains(id) {
            st.songIds.removeAll { $0 == id }
            st.updated = .now
        }
        delete(song)
        try? save()
    }

    func deleteSet(_ st: Setlist) {
        delete(st)
        try? save()
    }
}
