import GitrKit
import SwiftUI
import SwiftData

/// A public domain song that comes with the app (`classics.json`). `source` and `rights` record what
/// the words were checked against and why they're free to use.
struct Classic: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var author: String
    var year: Int
    var category: String
    var source: String
    var rights: String
    var text: String

    /// `year` is the printing the words were checked against, which can be long after they were written.
    var credit: String { "\(author), in print by \(String(year))" }

    static let all: [Classic] = {
        guard let url = Bundle.main.url(forResource: "classics", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Classic].self, from: data) else { return [] }
        return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }()

    static func groups(matching q: String) -> [(category: String, songs: [Classic])] {
        let hits = all.filter { q.isEmpty || $0.title.lowercased().contains(q) || $0.author.lowercased().contains(q) || $0.text.lowercased().contains(q) }
        return Dictionary(grouping: hits, by: \.category).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}

extension ModelContext {
    /// Copies a classic into the library. The copy keeps the classic's id, so adding it again
    /// returns the copy (with any edits) instead of making a second one.
    @discardableResult
    func add(_ classic: Classic) -> Song {
        let id = classic.id
        if let song = try? fetch(FetchDescriptor<Song>(predicate: #Predicate { $0.id == id })).first { return song }
        let song = Song(text: classic.text, id: id)
        insert(song)
        try? save()
        return song
    }
}

/// The free classics library: find a song, read it, and copy it to Songs to edit.
struct ClassicsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs
    @Query private var songs: [Song]
    @State private var filter = ""
    @State private var reading: Classic?

    var body: some View {
        if let reading { reader(reading) } else { list }
    }

    private var list: some View {
        let q = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let groups = Classic.groups(matching: q)
        let mine = Set(songs.map(\.id))
        return VStack(spacing: 0) {
            TopBar {
                HStack {
                    Text("Free classics").font(Theme.font(24, bold: true)).foregroundStyle(Theme.ink)
                    Spacer()
                    Button("Close") { dismiss() }.sn()
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Hint("Songs whose words are in the public domain in the United States. Add one to your songs, then change it any way you like.")
                        .padding(.horizontal, 16).padding(.top, 12)
                    SearchField(text: $filter, prompt: "Find a title, writer or words")
                        .padding(.horizontal, 16).padding(.top, 12)
                    if groups.isEmpty { EmptyState(message: "No classics match “\(q)”.") }
                    ForEach(groups, id: \.category) { group in
                        Text(group.category)
                            .font(Theme.font(18.4, bold: true)).foregroundStyle(Theme.label)
                            .padding(.horizontal, 16).padding(.top, 20)
                        TileLayout(minWidth: prefs.tileSize.min) {
                            ForEach(group.songs) { c in
                                Button { reading = c } label: {
                                    SongTile(title: c.title, artist: mine.contains(c.id) ? "In your songs" : c.author, size: prefs.tileSize)
                                }
                                .buttonStyle(TileButtonStyle())
                            }
                        }
                        .padding(.horizontal, 16).padding(.top, 10)
                    }
                    Spacer(minLength: 16)
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func reader(_ c: Classic) -> some View {
        let added = songs.contains { $0.id == c.id }
        return VStack(spacing: 0) {
            TopBar {
                HStack {
                    Button("Classics") { reading = nil }.sn()
                    Spacer()
                    Button(added ? "Open my copy" : "Add to my songs") {
                        let song = context.add(c)
                        prefs.tab = "songs"
                        router.openSong(song.id, nav: .init(list: [song.id]))
                        dismiss()
                    }
                    .sn(.primary)
                }
            }
            ScrollView {
                LyricView(text: c.text, fallbackTitle: c.title, scale: prefs.scale, weight: prefs.weight)
                Hint("\(c.credit). Public domain in the United States.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
    }
}
