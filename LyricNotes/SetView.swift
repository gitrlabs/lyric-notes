import GitrKit
import SwiftUI
import SwiftData

/// One setlist: venue, date, Start set / Add songs / Open in Maps / Arrange, and its songs in order.
struct SetView: View {
    let setId: String
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs
    @Query private var sets: [Setlist]
    @Query private var songs: [Song]
    @State private var arranging = false
    @State private var picking = false

    private var set: Setlist? { sets.first { $0.id == setId } }

    var body: some View {
        if let st = set {
            content(st)
        } else {
            Color.clear.onAppear { router.showHome() }
        }
    }

    private func content(_ st: Setlist) -> some View {
        let byId = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let ids = st.songIds.filter { byId[$0] != nil }
        return VStack(spacing: 0) {
            TopBar {
                HStack {
                    Button("Setlists") { router.showHome() }.sn()
                    Spacer()
                    Button("Edit details") { router.editingSet = .init(setId: st.id) }.sn()
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head(st, ids: ids)
                    if ids.isEmpty {
                        EmptyState(message: "This setlist is empty. Add songs from your library.")
                    } else {
                        TileLayout(minWidth: prefs.tileSize.min, down: prefs.flow == "down" && !arranging) {
                            ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                                if arranging {
                                    arrangeTile(st, ids: ids, index: i, song: byId[id]!)
                                } else {
                                    Button { router.openSong(id, nav: .init(list: ids, fromSet: true, setId: st.id)) } label: {
                                        SongTile(title: byId[id]!.title, artist: byId[id]!.artist, number: prefs.numbers ? i + 1 : nil, size: prefs.tileSize)
                                    }
                                    .buttonStyle(TileButtonStyle())
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
        }
        .background(Theme.background)
        .fullScreenCover(isPresented: $picking) { SongPickerSheet(set: st).dialogCover() }
    }

    private func head(_ st: Setlist, ids: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(st.venue.isEmpty ? "Untitled venue" : st.venue).font(Theme.font(32, bold: true))
            if !st.town.isEmpty { Text(st.town).font(Theme.font(20.8, bold: true)).foregroundStyle(Theme.dim) }
            let when = Gig.whenText(st)
            Text(when.isEmpty ? "No date set" : when).font(Theme.font(20.8, bold: true))
            Text(ids.count == 1 ? "1 song" : "\(ids.count) songs").font(Theme.font(18.4, bold: true)).foregroundStyle(Theme.label)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                Button("Start set") {
                    if let first = ids.first { router.openSong(first, nav: .init(list: ids, fromSet: true, setId: st.id)) }
                }
                .sn(.primary)
                .disabled(ids.isEmpty)
                Button("Add songs") { picking = true }.sn()
                if (!st.town.isEmpty || !st.address.isEmpty), let url = Gig.mapsURL(st) {
                    Link("Open in Maps", destination: url).sn()
                }
                Button(arranging ? "Done arranging" : "Arrange") { arranging.toggle() }
                    .sn(arranging ? .selected : .normal)
                    .disabled(ids.isEmpty)
            }
            .padding(.top, 12)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }

    private func arrangeTile(_ st: Setlist, ids: [String], index i: Int, song: Song) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(song.title).font(Theme.font(prefs.tileSize.font, bold: true)).padding(.trailing, 26)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                Button("Up") { move(st, ids, i, -1) }.sn(minHeight: 44).disabled(i == 0)
                    .accessibilityLabel("Move \(song.title) up")
                Button("Down") { move(st, ids, i, 1) }.sn(minHeight: 44).disabled(i == ids.count - 1)
                    .accessibilityLabel("Move \(song.title) down")
                Button("Remove") {
                    var next = ids
                    next.remove(at: i)
                    st.songIds = next
                    st.updated = .now
                    if next.isEmpty { arranging = false }
                }
                .sn(.danger, minHeight: 44)
                .accessibilityLabel("Remove \(song.title) from this set")
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, minHeight: prefs.tileSize.height - 28, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.line, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            Text("\(i + 1)").font(Theme.font(15.2)).foregroundStyle(Theme.dim).padding(.top, 9).padding(.trailing, 13)
        }
    }

    private func move(_ st: Setlist, _ ids: [String], _ i: Int, _ d: Int) {
        let j = i + d
        guard ids.indices.contains(j) else { return }
        var next = ids
        next.swapAt(i, j)
        st.songIds = next
        st.updated = .now
    }
}

/// "Add songs": tap songs in the order you'll play them.
struct SongPickerSheet: View {
    let set: Setlist
    @Environment(\.dismiss) private var dismiss
    @Query private var songs: [Song]
    @State private var picks: [String] = []
    @State private var filter = ""

    var body: some View {
        let inSet = Set(set.songIds)
        let q = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let list = songs.sorted(by: Song.byTitle).filter { q.isEmpty || $0.title.lowercased().contains(q) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Add songs").font(Theme.font(24, bold: true))
            Hint("Tap songs in the order you’ll play them.")
            SearchField(text: $filter)
            ScrollView {
                VStack(spacing: 8) {
                    if songs.isEmpty { Hint("Your library is empty. Add songs on the Songs tab first.") }
                    else if list.isEmpty { Hint("No songs match “\(q)”.") }
                    ForEach(list) { s in
                        let already = inSet.contains(s.id)
                        let pos = picks.firstIndex(of: s.id)
                        Button {
                            if let pos { picks.remove(at: pos) } else { picks.append(s.id) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: already || pos != nil ? "checkmark.square.fill" : "square")
                                    .imageScale(.large)
                                    .foregroundStyle(already || pos != nil ? Theme.accent : Theme.dim)
                                Text(s.title).font(Theme.font(19.2, bold: true)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                                Spacer()
                                if already { Text("In this set").font(Theme.font(16, bold: true)).foregroundStyle(Theme.label) }
                                else if let pos { Text("#\(pos + 1)").font(Theme.font(16, bold: true)).foregroundStyle(Theme.label) }
                            }
                            .padding(.horizontal, 13)
                            .frame(minHeight: 56)
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 2))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(already)
                        .opacity(already ? 0.5 : 1)
                    }
                }
            }
            HStack {
                Button("Cancel") { dismiss() }.sn()
                Spacer()
                Button(picks.isEmpty ? "Add songs" : picks.count == 1 ? "Add 1 song" : "Add \(picks.count) songs") {
                    let ids = Set(songs.map(\.id))
                    set.songIds = set.songIds.filter(ids.contains) + picks
                    set.updated = .now
                    dismiss()
                }
                .sn(.primary)
                .disabled(picks.isEmpty)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(18)
    }
}

/// "New setlist" / "Setlist details".
struct SetDialog: View {
    let request: Router.SetRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Query private var sets: [Setlist]
    @State private var venue = ""
    @State private var town = ""
    @State private var address = ""
    @State private var date = Date.now
    @State private var hasTime = false
    @State private var time = Date.now
    @State private var confirmDelete = false
    @State private var loaded = false
    @FocusState private var venueFocused: Bool

    private var existing: Setlist? { request.setId.flatMap { id in sets.first { $0.id == id } } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(existing == nil ? "New setlist" : "Setlist details").font(Theme.font(24, bold: true))
                Field(label: "Venue") {
                    TextField("", text: $venue, prompt: Text("Where you’re playing").foregroundStyle(Theme.dim)).focused($venueFocused).inputBox()
                }
                Field(label: "Town") {
                    TextField("", text: $town, prompt: Text("Town or city").foregroundStyle(Theme.dim)).inputBox()
                }
                Field(label: "Street address (optional)") {
                    TextField("", text: $address, prompt: Text("Makes the map link exact").foregroundStyle(Theme.dim)).inputBox()
                }
                Field(label: "Date") {
                    DatePicker("Date", selection: $date, displayedComponents: .date).labelsHidden().inputBox()
                }
                Field(label: "Start time") {
                    if hasTime {
                        HStack {
                            DatePicker("Start time", selection: $time, displayedComponents: .hourAndMinute).labelsHidden()
                            Spacer()
                            Button("No time") { hasTime = false }.sn(minHeight: 40)
                        }
                        .inputBox()
                    } else {
                        Button("Add a start time") { hasTime = true }.sn()
                    }
                }
                HStack {
                    if existing != nil { Button("Delete setlist") { confirmDelete = true }.sn(.danger) }
                    Spacer()
                    Button("Cancel") { dismiss() }.sn()
                    Button(existing == nil ? "Create setlist" : "Save setlist") { save() }.sn(.primary)
                }
                .padding(.top, 4)
            }
            .foregroundStyle(Theme.ink)
            .padding(18)
        }
        .onAppear(perform: load)
        .alert("Delete the setlist for “\(existing?.venue.isEmpty == false ? existing!.venue : "this gig")”?", isPresented: $confirmDelete) {
            Button("Delete setlist", role: .destructive) {
                guard let st = existing else { return }
                if router.screen == .set(st.id) { router.showHome() }
                context.deleteSet(st)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your songs stay in your library.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let st = existing else { return }
        venue = st.venue
        town = st.town
        address = st.address
        date = Gig.date(st.date) ?? .now
        if let t = Gig.time(st.time) { hasTime = true; time = t }
    }

    private func save() {
        let v = venue.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { venueFocused = true; return }
        let t = town.trimmingCharacters(in: .whitespaces), a = address.trimmingCharacters(in: .whitespaces)
        let d = Gig.dayString(date), tm = hasTime ? Gig.timeString(time) : ""
        if let st = existing {
            st.venue = v; st.town = t; st.address = a; st.date = d; st.time = tm; st.updated = .now
            try? context.save()
            dismiss()
        } else {
            let st = Setlist(venue: v, town: t, address: a, date: d, time: tm)
            context.insert(st)
            try? context.save()
            dismiss()
            router.openSet(st.id)
        }
    }
}
