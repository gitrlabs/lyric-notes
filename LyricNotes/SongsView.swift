import GitrKit
import SwiftUI
import SwiftData

/// The home screen: Songs and Setlists tabs, with Add song / New setlist and Settings.
/// The header buttons are outlined in the accent color.
struct HomeView: View {
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs

    var body: some View {

        VStack(spacing: 0) {
            TopBar {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { tabs; Spacer(minLength: 8); actions }
                    VStack(alignment: .leading, spacing: 8) { tabs; actions }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ScrollView {
                if prefs.tab == "sets" { SetsPane() } else { SongsPane() }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.background)
    }

    private var tabs: some View {
        HStack(spacing: 6) {
            tabButton("Songs", tab: "songs")
            tabButton("Setlists", tab: "sets")
        }
    }

    /// Outlined in Miami Blue with stage-white text. The selected tab gets a heavier border.
    private func tabButton(_ title: String, tab: String) -> some View {
        let on = prefs.tab == tab
        return Button { prefs.tab = tab } label: { Text(title).frame(minWidth: 76) }
            .buttonStyle(SNButtonStyle(kind: .outlined(Theme.accent), size: 18.4, borderWidth: on ? 4 : 2))
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var actions: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            if prefs.tab == "sets" {
                Button("New setlist") { router.editingSet = .init(setId: nil) }.sn(.outlined(Theme.accent))
            } else {
                Button("New song") { router.editing = .init(songId: nil) }.sn(.outlined(Theme.accent))
                Button("Free classics") { router.showClassics = true }.sn(.outlined(Theme.accent))
            }
            Button("Settings") { router.showSettings = true }.sn(.outlined(Theme.accent))
        }
    }
}

/// How the Songs tab orders and groups songs.
enum SongSort: String, CaseIterable, Identifiable {
    case title, artist, key, recent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: "Title (A–Z)"
        case .artist: "Artist"
        case .key: "Key"
        case .recent: "Recently edited"
        }
    }

    /// Songs in display order, in groups with a heading (or one group without a heading).
    func groups(_ songs: [Song]) -> [(heading: String?, songs: [Song])] {
        let byTitle = songs.sorted(by: Song.byTitle)
        func grouped(_ name: (Song) -> String?, missing: String, first: String? = nil) -> [(heading: String?, songs: [Song])] {
            var dict: [String: [Song]] = [:]
            for s in byTitle { dict[name(s) ?? missing, default: []].append(s) }
            // `first` leads, `missing` ("No artist" etc.) goes last, the rest A–Z.
            let rank: (String) -> Int = { $0 == first ? 0 : $0 == missing ? 2 : 1 }
            let keys = dict.keys.sorted { a, b in
                rank(a) != rank(b) ? rank(a) < rank(b) : a.localizedStandardCompare(b) == .orderedAscending
            }
            return keys.map { (heading: $0, songs: dict[$0]!) }
        }
        switch self {
        case .title:
            return [(nil, byTitle)]
        case .recent:
            return [(nil, songs.sorted { $0.updated > $1.updated })]
        case .artist:
            return grouped({ $0.artist }, missing: "No artist")
        case .key:
            return grouped({ s in let k = s.lyrics.key; return k.isEmpty ? nil : k }, missing: "No key")
        }
    }
}

/// The Songs tab: a filter, a sort menu and a grid of song tiles.
struct SongsPane: View {
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs
    @Query private var songs: [Song]
    @State private var filter = ""

    var body: some View {

        let q = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let matching = songs.filter { q.isEmpty || $0.title.lowercased().contains(q) || ($0.artist ?? "").lowercased().contains(q) }
        let groups = prefs.sort.groups(matching)
        let ids = groups.flatMap { $0.songs.map(\.id) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                SearchField(text: $filter, prompt: "Find a song or artist")
                sortMenu
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            if songs.isEmpty {
                EmptyState(title: "No songs yet", message: "Tap New song to paste or type lyrics, or start with one of the free classics.", actionTitle: "New song") {
                    router.editing = .init(songId: nil)
                }
            } else if ids.isEmpty {
                EmptyState(message: "No songs match “\(q)”.")
            } else {
                ForEach(groups, id: \.heading) { group in
                    if let heading = group.heading {
                        Text(heading)
                            .font(Theme.font(18.4, bold: true))
                            .foregroundStyle(Theme.label)
                            .padding(.horizontal, 16)
                            .padding(.top, 20)
                    }
                    TileLayout(minWidth: prefs.tileSize.min, down: prefs.flow == "down") {
                        ForEach(group.songs) { s in
                            Button { router.openSong(s.id, nav: .init(list: ids)) } label: {
                                SongTile(title: s.title, artist: prefs.sort == .artist ? nil : s.artist, size: prefs.tileSize)
                            }
                            .buttonStyle(TileButtonStyle())
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, group.heading == nil ? 16 : 10)
                }
                Spacer(minLength: 16)
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort songs", selection: Binding(get: { prefs.sort }, set: { prefs.songSort = $0.rawValue })) {
                ForEach(SongSort.allCases) { Text($0.label).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.arrow.down").imageScale(.small)
                Text(prefs.sort.label).lineLimit(1)
            }
            .font(Theme.font(17.6, bold: true))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 2))
        }
        .accessibilityLabel("Sort songs, \(prefs.sort.label)")
    }
}

/// `.tile`: title in large bold type (with its number in a set, if turned on), artist below.
struct SongTile: View {
    let title: String
    let artist: String?
    var number: Int?
    let size: TileSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(number.map { "\($0). " } ?? "").foregroundStyle(Theme.label) + Text(title))
                .font(Theme.font(size.font, bold: true))
                .foregroundStyle(Theme.ink)
            if let artist {
                Text(artist)
                    .font(Theme.font(max(16, size.font * 0.62), bold: true))
                    .foregroundStyle(Theme.dim)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: size.height - 28, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

/// The Setlists tab: next gig featured, then upcoming, past and undated sets.
struct SetsPane: View {
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs
    @Query private var sets: [Setlist]
    @Query private var songs: [Song]

    var body: some View {
        if sets.isEmpty {
            EmptyState(title: "No setlists yet", message: "Create one for your next gig, then fill it with songs from your library.", actionTitle: "New setlist") {
                router.editingSet = .init(setId: nil)
            }
        } else {
            let g = Gig.sorted(sets)
            VStack(alignment: .leading, spacing: 0) {
                if let next = g.upcoming.first {
                    groupHeader("Next gig")
                    card(next, style: .featured).padding(.horizontal, 16).padding(.top, 12)
                }
                group("Upcoming", g.upcoming, .normal)
                group("Past", g.past, .past)
                group("No date", g.undated, .normal)
            }
            .padding(.bottom, 16)
        }
    }

    private func groupHeader(_ text: String) -> some View {
        Text(text).font(Theme.font(18.4, bold: true)).foregroundStyle(Theme.dim).padding(.horizontal, 16).padding(.top, 20)
    }

    @ViewBuilder
    private func group(_ label: String, _ items: [Setlist], _ style: SetCard.Style) -> some View {
        if !items.isEmpty {
            groupHeader(label)
            TileLayout(minWidth: prefs.tileSize.min) {
                ForEach(items) { card($0, style: style) }
            }
            .padding(16)
        }
    }

    private func card(_ st: Setlist, style: SetCard.Style) -> some View {
        let ids = Set(songs.map(\.id))
        return Button { router.openSet(st.id) } label: {
            SetCard(set: st, count: st.songIds.filter(ids.contains).count, style: style, size: prefs.tileSize)
        }
        .buttonStyle(TileButtonStyle(border: style == .featured ? Theme.accent : Theme.line, borderWidth: style == .featured ? 3 : 2))
        .opacity(style == .past ? 0.7 : 1)
    }
}

/// `.set-card`
struct SetCard: View {
    enum Style { case normal, featured, past }
    let set: Setlist
    let count: Int
    let style: Style
    let size: TileSize

    var body: some View {
        let f = size.font
        VStack(alignment: .leading, spacing: 4) {
            Text(set.venue.isEmpty ? "Untitled venue" : set.venue)
                .font(Theme.font(style == .featured ? f * 1.3 : f, bold: true))
                .foregroundStyle(Theme.ink)
                .padding(.trailing, style == .featured ? 90 : 0)
            if !set.town.isEmpty {
                Text(set.town).font(Theme.font(max(16, f * 0.55), bold: true)).foregroundStyle(Theme.dim)
            }
            let when = Gig.whenText(set)
            Text(when.isEmpty ? "No date set" : when).font(Theme.font(max(16, f * 0.55), bold: true)).foregroundStyle(Theme.ink)
            Text(count == 1 ? "1 song" : "\(count) songs").font(Theme.font(16)).foregroundStyle(Theme.dim)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: (style == .featured ? size.height * 1.35 : size.height) - 28, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .overlay(alignment: .topTrailing) {
            if style == .featured {
                Text(Gig.countdown(set.date)).font(Theme.font(15.2, bold: true)).foregroundStyle(Theme.label).padding(.top, 9).padding(.trailing, 13)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
