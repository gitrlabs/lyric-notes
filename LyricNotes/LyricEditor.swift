import GitrKit
import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

/// New song / Edit song: title, artist and key, then sections of words. Each section is typed as text
/// or marked up by tapping its words. "Edit as text" shows the whole song as plain text.
struct EditorView: View {
    let request: Router.EditRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(Router.self) private var router
    @Query private var songs: [Song]
    @State private var model = EditorModel()
    @State private var loaded = false
    @State private var confirmDelete = false
    @State private var importing = false
    @State private var message = ""
    @State private var naming: NameRequest?
    @State private var addingChord = false
    @State private var deleting: SectionRef?
    @FocusState private var titleFocused: Bool

    struct NameRequest: Identifiable { let id = UUID(); let section: UUID? }
    struct SectionRef: Identifiable { let id: UUID }

    private var existing: Song? { request.songId.flatMap { id in songs.first { $0.id == id } } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                // Lazy, so a long song builds only the sections on screen when the editor opens.
                LazyVStack(alignment: .leading, spacing: 12) { content }
                    .foregroundStyle(Theme.ink)
                    .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            if model.selection != nil { markBar }
            actionBar
        }
        .background(Theme.background)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            model.load(existing?.text ?? "", isNew: existing == nil)
        }
        .background { presenters }
    }

    private var presenters: some View {
        Color.clear
            .fullScreenCover(item: $naming) { req in
                NamePickerSheet(isNew: req.section == nil, current: req.section.flatMap { id in model.index(of: id).map { model.sections[$0].name } }) { name in
                    if let id = req.section, let i = model.index(of: id) { model.sections[i].name = name }
                    else { model.addSection(named: name) }
                }
                .dialogCover()
            }
            .fullScreenCover(isPresented: $addingChord) {
                ChordPickerSheet(word: model.firstPicked ?? LyricWord("")) { name, letter in model.setChord(name, at: letter) }
                    .dialogCover()
            }
            .alert("Delete “\(existing?.title ?? "this song")”?", isPresented: $confirmDelete) {
                Button("Delete song", role: .destructive, action: deleteSong)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It will also be removed from your setlists. This can’t be undone.")
            }
            .alert(item: $deleting) { ref in
                Alert(
                    title: Text("Delete this section and its words?"),
                    primaryButton: .destructive(Text("Delete section")) { model.delete(ref.id) },
                    secondaryButton: .cancel()
                )
            }
            // ChordPro and LRC files have no system type of their own, so any file can be picked.
            .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .text, .data]) { result in
                guard case .success(let url) = result else { message = "Couldn’t open that file."; return }
                importFile(url)
            }
    }

    @ViewBuilder private var content: some View {
        HStack {
            Text(existing == nil ? "New song" : "Edit song").font(Theme.font(24, bold: true))
            Spacer()
            Button(model.raw ? "Edit with boxes" : "Edit as text") { model.setRaw(!model.raw) }.sn()
        }
        if model.raw {
            Hint("The whole song as text. [Verse 1] starts a section, [G] puts a chord in front of a letter, ==words== are highlighted, and {1:words}, {2:words} and {1+2:words} say who sings.")
            MonoTextEditor(text: $model.rawText, size: 15.2, minLines: 18, maxLines: 30)
                .accessibilityLabel("Song as text")
        } else {
            boxes
        }
    }

    @ViewBuilder private var boxes: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            Button("Paste lyrics", action: paste).sn(.outlined(Theme.accent))
            Button("Import a file") { importing = true }.sn(.outlined(Theme.accent))
            if existing == nil {
                ShareLink("Download template", items: Self.templates).labelStyle(.titleOnly).sn()
            }
        }
        Hint("Works with plain text, ChordPro and LRC files, and chords typed above the words.")
        if existing == nil {
            Hint("The template is a blank text file to fill in and import, with a finished example.")
        }
        if !message.isEmpty { StatusNote(text: message) }
        Field(label: "Title") { TextField("", text: $model.title).focused($titleFocused).inputBox() }
        Field(label: "Artist") { TextField("", text: $model.artist).inputBox() }
        Field(label: "Key") {
            Menu {
                Button("None") { model.key = "" }
                Section("Major") { ForEach(Self.majorKeys, id: \.self) { k in Button(k) { model.key = k } } }
                Section("Minor") { ForEach(Self.minorKeys, id: \.self) { k in Button(k) { model.key = k } } }
            } label: {
                HStack {
                    Text(model.key.isEmpty ? "None" : model.key).font(Theme.font(19.2, bold: true))
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").foregroundStyle(Theme.dim)
                }
                .inputBox()
            }
        }
        ForEach(Array(model.sections.enumerated()), id: \.element.id) { i, s in sectionBox(i, s) }
        Button("Add section") { naming = NameRequest(section: nil) }
            .buttonStyle(SNButtonStyle(kind: .dashed, minHeight: 56, size: 18.4, fill: true))
    }

    /// The blank song file and a filled-in example, both in the format "Import a file" reads.
    static let templates = ["Song Template", "Song Example"].compactMap { Bundle.main.url(forResource: $0, withExtension: "txt") }

    static let majorKeys = ["C", "C#", "Db", "D", "Eb", "E", "F", "F#", "Gb", "G", "Ab", "A", "Bb", "B", "Cb"]
    static let minorKeys = ["Cm", "C#m", "Dm", "D#m", "Ebm", "Em", "Fm", "F#m", "Gm", "G#m", "Abm", "Am", "A#m", "Bbm", "Bm"]

    // MARK: Sections

    private func sectionBox(_ i: Int, _ s: EditorModel.Section) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowLayout(spacing: 8, lineSpacing: 8) {
                Button { naming = NameRequest(section: s.id) } label: {
                    Text(s.name.isEmpty ? "Name this section" : s.name).foregroundStyle(Theme.label)
                }
                .sn(size: 20)
                .accessibilityHint("Changes the section’s name")
                HStack(spacing: 0) {
                    Button("Type") { setMarking(s.id, false) }.sn(s.marking ? .normal : .selected)
                    Button("Mark up") { setMarking(s.id, true) }.sn(s.marking ? .selected : .normal).disabled(s.isEmpty)
                }
                Button("Up") { model.move(s.id, by: -1) }.sn().disabled(i == 0)
                Button("Down") { model.move(s.id, by: 1) }.sn().disabled(i == model.sections.count - 1)
                Button("Delete") { if s.isEmpty { model.delete(s.id) } else { deleting = SectionRef(id: s.id) } }.sn(.danger)
            }
            if s.marking {
                Hint("Tap a word, or tap the first and last word of a phrase. Then choose a mark below.")
                markLines(s)
            } else {
                MonoTextEditor(text: bodyBinding(s.id), prompt: "Type or paste the words here", size: 20, minLines: 4, maxLines: 16, plain: true)
                    .accessibilityLabel("\(s.name) words")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line, lineWidth: 2))
    }

    /// By id, so a text box that is going away can't write to another section or past the end.
    private func bodyBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { model.index(of: id).map { model.sections[$0].body } ?? "" },
            set: { text in if let i = model.index(of: id) { model.sections[i].body = text } }
        )
    }

    private func setMarking(_ id: UUID, _ on: Bool) {
        guard let i = model.index(of: id) else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        model.sections[i].marking = on
        if model.selection?.section == id { model.selection = nil }
    }

    private func markLines(_ s: EditorModel.Section) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(EditorModel.lines(s.body).enumerated()), id: \.offset) { n, raw in
                if EditorModel.isLyric(raw) {
                    let line = LyricLine(raw)
                    let picked = model.selection.map { sel in
                        sel.section == s.id ? Set(line.words.indices.filter { sel.contains(.init(line: n, word: $0)) }) : []
                    } ?? []
                    LyricLineView(line: line, size: 22, selected: picked) { w in model.tap(section: s.id, .init(line: n, word: w)) }
                } else if !raw.allSatisfy(\.isWhitespace) {
                    Text(raw).font(Theme.font(17.6, italic: true)).foregroundStyle(Theme.dim)
                } else {
                    Color.clear.frame(height: 6)
                }
            }
        }
    }

    /// What to do with the picked words.
    private var markBar: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            Button("Highlight") { model.toggleHighlight() }.sn(.primary)
            ForEach(SingerPart.allCases, id: \.self) { part in
                Button(part.label) { model.setPart(part) }.sn()
            }
            Button(model.firstPicked?.chords.isEmpty == false ? "Change chord" : "Add chord") { addingChord = true }.sn()
            Button("Clear") { model.clearMarks() }.sn(.danger)
            Button("Done") { model.selection = nil }.sn()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    // MARK: Actions

    private var actionBar: some View {
        HStack(spacing: 8) {
            if existing != nil { Button("Delete song") { confirmDelete = true }.sn(.danger) }
            Spacer()
            Button("Cancel") { dismiss() }.sn()
            Button("Save song", action: save).sn(.primary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func paste() {
        guard let text = UIPasteboard.general.string, model.add(imported: text) else {
            message = "There’s no text to paste. Copy the lyrics first, then tap Paste lyrics."
            return
        }
        message = "Lyrics pasted. Check the sections below."
    }

    private func importFile(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let text = Self.text(from: data) else {
            message = "Couldn’t read that file. Try a plain text (.txt) file."
            return
        }
        guard model.add(imported: text) else { message = "That file has no lyrics in it."; return }
        if model.title.trimmingCharacters(in: .whitespaces).isEmpty { model.title = url.deletingPathExtension().lastPathComponent }
        message = "Added from \(url.lastPathComponent)."
    }

    /// Text in UTF-8, UTF-16 (with its marker) or the older Windows encoding. nil for files that aren't text.
    static func text(from data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        guard !data.contains(0) else { return nil }
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
    }

    private func save() {
        if !model.raw && model.title.trimmingCharacters(in: .whitespaces).isEmpty {
            message = "Give the song a title first."
            titleFocused = true
            return
        }
        context.saveSong(text: model.text, existing: existing)
        dismiss()
    }

    private func deleteSong() {
        guard let s = existing else { return }
        if router.screen == .song && router.currentId == s.id {
            router.nav.list.removeAll { $0 == s.id }
            router.goBack()
        }
        context.deleteSong(s)
        dismiss()
    }
}

/// Section name picker.
struct NamePickerSheet: View {
    let isNew: Bool
    let current: String?
    let apply: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(isNew ? "Add a section" : "Section name").font(Theme.font(24, bold: true))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), spacing: 7)], spacing: 7) {
                    ForEach(EditorModel.names, id: \.self) { n in
                        Button(n) { use(n) }.sn(current == n ? .primary : .normal, minHeight: 56, size: 18.4, fill: true)
                    }
                }
                HStack(spacing: 8) {
                    TextField("", text: $custom, prompt: Text("Or type your own").foregroundStyle(Theme.dim))
                        .onSubmit { use(custom) }
                        .inputBox(size: 16.8, minHeight: 48)
                        .accessibilityLabel("Custom section name")
                    Button("Use") { use(custom) }.sn()
                }
                HStack { Spacer(); Button("Cancel") { dismiss() }.sn() }
            }
            .foregroundStyle(Theme.ink)
            .padding(18)
        }
        .onAppear { if !isNew { custom = current ?? "" } }
    }

    private func use(_ n: String) {
        // Brackets would end the section heading early.
        let t = n.filter { $0 != "[" && $0 != "]" }.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        // "[A]" would be read as a chord, not a section name.
        apply(Music.isChord(t) ? "Section \(t)" : t)
        dismiss()
    }
}

/// Picks a chord by root, type and bass note, and the letter it sits over.
struct ChordPickerSheet: View {
    let word: LyricWord
    /// The chord (nil to remove) and the letter it goes over.
    let apply: (String?, Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var root = "G"
    @State private var quality = ""
    @State private var bass = ""
    @State private var flats = false
    @State private var letter = 0

    static let sharpRoots = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let flatRoots = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
    static let qualities = ["", "m", "7", "m7", "maj7", "6", "m6", "9", "add9", "sus2", "sus4", "7sus4", "5", "dim", "dim7", "m7b5", "aug"]

    private var chord: String { root + quality + (bass.isEmpty ? "" : "/" + bass) }
    private var roots: [String] { flats ? Self.flatRoots : Self.sharpRoots }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(word.chords.isEmpty ? "Add a chord" : "Change chord").font(Theme.font(24, bold: true))
                        Spacer()
                        Button("Cancel") { dismiss() }.sn()
                    }
                    if word.text.count > 1 {
                        heading("Over which letter?")
                        FlowLayout(spacing: 4, lineSpacing: 6) {
                            ForEach(Array(word.text.enumerated()), id: \.offset) { i, ch in
                                Button(String(ch)) { letter = i }
                                    .buttonStyle(SNButtonStyle(kind: letter == i ? .primary : .normal, minHeight: 48, size: 22, hPad: 12))
                                    .accessibilityLabel("Letter \(i + 1), \(String(ch))")
                            }
                        }
                    }
                    HStack {
                        heading("Root")
                        Spacer()
                        HStack(spacing: 0) {
                            Button("♯") { setFlats(false) }.sn(flats ? .normal : .selected, size: 20.8).accessibilityLabel("Sharps")
                            Button("♭") { setFlats(true) }.sn(flats ? .selected : .normal, size: 20.8).accessibilityLabel("Flats")
                        }
                    }
                    grid(69) { ForEach(roots, id: \.self) { r in button(r, on: r == root) { root = r } } }
                    heading("Type")
                    grid(92) { ForEach(Self.qualities, id: \.self) { q in button(root + q, on: q == quality) { quality = q } } }
                    heading("Bass note (slash chord)")
                    grid(69) {
                        button("None", on: bass.isEmpty) { bass = "" }
                        ForEach(roots, id: \.self) { r in button("/" + r, on: r == bass) { bass = r } }
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(18)
            }
            HStack(spacing: 8) {
                if !word.chords.isEmpty { Button("Remove") { apply(nil, 0); dismiss() }.sn(.danger) }
                Spacer()
                Button("Use \(chord)") { apply(chord, letter); dismiss() }.sn(.primary)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .onAppear(perform: load)
    }

    /// Starts from the word's first chord.
    private func load() {
        guard let c = word.chords.first else { return }
        letter = min(c.at, max(0, word.text.count - 1))
        guard let p = Music.chordParts(c.name), Self.qualities.contains(p.quality) else { return }
        let b = p.bass ?? ""
        flats = [p.root, b].contains { $0.count > 1 && $0.hasSuffix("b") }
        guard roots.contains(p.root), b.isEmpty || roots.contains(b) else { return }
        root = p.root
        quality = p.quality
        bass = b
    }

    private func setFlats(_ on: Bool) {
        guard on != flats else { return }
        let i = roots.firstIndex(of: root), j = roots.firstIndex(of: bass)
        flats = on
        if let i { root = roots[i] }
        if let j { bass = roots[j] }
    }

    private func heading(_ t: String) -> some View { Text(t).font(Theme.font(18.4, bold: true)).padding(.top, 6) }

    private func button(_ t: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(t, action: action).sn(on ? .primary : .normal, minHeight: 56, size: 19.2, fill: true)
    }

    private func grid<C: View>(_ min: CGFloat, @ViewBuilder _ content: () -> C) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min), spacing: 7)], spacing: 7, content: content)
    }
}
