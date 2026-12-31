import GitrKit
import Foundation

/// State of the song editor: the header boxes, the sections, and the words picked in Mark up mode.
@Observable
final class EditorModel {
    struct Section: Identifiable, Equatable {
        let id = UUID()
        var name: String
        var body = ""
        /// Showing tappable words instead of the text box.
        var marking = false

        var isEmpty: Bool { body.allSatisfy(\.isWhitespace) }
    }

    /// A word's place in a section: line of the body, then word in the line.
    struct Spot: Equatable, Comparable {
        var line: Int
        var word: Int
        static func < (a: Spot, b: Spot) -> Bool { a.line != b.line ? a.line < b.line : a.word < b.word }
    }

    struct Selection: Equatable {
        var section: UUID
        var from: Spot
        var to: Spot
        var isSingle: Bool { from == to }
        func contains(_ s: Spot) -> Bool { s >= from && s <= to }
    }

    static let names = ["Intro", "Verse", "Pre-Chorus", "Chorus", "Post-Chorus", "Bridge", "Refrain", "Interlude", "Breakdown", "Tag", "Outro"]

    var title = ""
    var artist = ""
    var key = ""
    var extra: [(key: String, value: String)] = []
    var sections: [Section] = []
    var selection: Selection?
    var raw = false
    var rawText = ""

    func load(_ text: String, isNew: Bool) {
        let l = Lyrics(text)
        title = l.title
        artist = l.artist
        key = l.key
        extra = l.extra
        sections = l.sections.map { Section(name: $0.name, body: $0.body) }
        if sections.isEmpty && isNew { sections = [Section(name: "Verse 1"), Section(name: "Chorus")] }
        selection = nil
    }

    private var boxesText: String {
        var l = Lyrics()
        l.title = title.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled" : title
        l.artist = artist
        l.key = key
        l.extra = extra
        for s in sections where !s.isEmpty {
            // Only the first section can go without a name: another one would join the section before it.
            l.sections.append(.init(name: s.name.isEmpty && !l.sections.isEmpty ? "Lyrics" : s.name, body: s.body))
        }
        return l.text
    }

    var text: String { raw ? rawText : boxesText }

    func setRaw(_ on: Bool) {
        if on { rawText = boxesText } else { load(rawText, isNew: false) }
        raw = on
        selection = nil
    }

    func index(of id: UUID) -> Int? { sections.firstIndex { $0.id == id } }

    // MARK: Sections

    /// Adds a section, numbering repeats (Verse 1, Verse 2…).
    func addSection(named name: String) {
        func base(_ s: String) -> (String, Int?) {
            guard let m = s.wholeMatch(of: #/(.*?)\s+(\d{1,2})/#) else { return (s.lowercased(), nil) }
            return (m.1.lowercased(), Int(m.2))
        }
        let same = sections.indices.filter { base(sections[$0].name).0 == name.lowercased() }
        guard !same.isEmpty else { sections.append(Section(name: name)); return }
        for (k, i) in same.enumerated() where base(sections[i].name).1 == nil { sections[i].name += " \(k + 1)" }
        let last = same.compactMap { base(sections[$0].name).1 }.max() ?? 0
        sections.append(Section(name: "\(name) \(last + 1)"))
    }

    func move(_ id: UUID, by d: Int) {
        guard let i = index(of: id), sections.indices.contains(i + d) else { return }
        sections.swapAt(i, i + d)
    }

    func delete(_ id: UUID) {
        sections.removeAll { $0.id == id }
        if selection?.section == id { selection = nil }
    }

    /// Adds pasted or imported text, in any format `LyricImport` reads. Fills a song with no words yet;
    /// otherwise goes after the existing sections. Returns false when there was nothing in it.
    @discardableResult
    func add(imported text: String) -> Bool {
        let l = Lyrics(LyricImport.convert(text))
        guard !l.sections.isEmpty else { return false }
        if title.trimmingCharacters(in: .whitespaces).isEmpty { title = l.title }
        if artist.trimmingCharacters(in: .whitespaces).isEmpty { artist = l.artist }
        if key.isEmpty { key = l.key }
        if extra.isEmpty { extra = l.extra }
        if sections.allSatisfy(\.isEmpty) { sections = [] }
        sections += l.sections.map { Section(name: $0.name, body: $0.body) }
        selection = nil
        return true
    }

    // MARK: Mark up

    static func lines(_ body: String) -> [String] {
        body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// First tap picks a word, a second tap picks everything up to that word, a third starts again.
    func tap(section id: UUID, _ spot: Spot) {
        if let s = selection, s.section == id, s.isSingle {
            selection = s.from == spot ? nil : .init(section: id, from: min(s.from, spot), to: max(s.from, spot))
        } else {
            selection = .init(section: id, from: spot, to: spot)
        }
    }

    /// Changes every picked word and writes the lines back.
    func change(_ edit: (inout LyricWord) -> Void) {
        guard let sel = selection, let i = index(of: sel.section) else { return }
        var lines = Self.lines(sections[i].body)
        for n in sel.from.line...sel.to.line where lines.indices.contains(n) && Self.isLyric(lines[n]) {
            var line = LyricLine(lines[n])
            for w in line.words.indices where sel.contains(Spot(line: n, word: w)) { edit(&line.words[w]) }
            // A chord-only word whose chord was removed has nothing left to show.
            line.words.removeAll { $0.text.isEmpty && $0.chords.isEmpty }
            lines[n] = line.markup
        }
        sections[i].body = lines.joined(separator: "\n")
    }

    /// Lines with words to tap: not blank, a note or a pasted section name.
    static func isLyric(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return !t.isEmpty && !t.hasPrefix(">") && Lyrics.sectionName(t) == nil
    }

    private var pickedWords: [LyricWord] {
        guard let sel = selection, let i = index(of: sel.section) else { return [] }
        return Self.lines(sections[i].body).enumerated().flatMap { n, raw -> [LyricWord] in
            guard Self.isLyric(raw), n >= sel.from.line, n <= sel.to.line else { return [] }
            return LyricLine(raw).words.enumerated().filter { sel.contains(Spot(line: n, word: $0.offset)) }.map(\.element)
        }
    }

    var firstPicked: LyricWord? { pickedWords.first }

    func toggleHighlight() {
        let on = !pickedWords.allSatisfy(\.highlight)
        change { $0.highlight = on }
    }

    func setPart(_ part: SingerPart) {
        let same = pickedWords.allSatisfy { $0.part == part }
        change { $0.part = same ? nil : part }
    }

    func clearMarks() {
        change { $0.highlight = false; $0.part = nil; $0.chords = [] }
        selection = nil
    }

    /// Puts a chord over the picked word at a letter, replacing one already there. nil removes the word's chords.
    func setChord(_ name: String?, at letter: Int) {
        guard var sel = selection else { return }
        sel.to = sel.from
        selection = sel
        change { w in
            guard let name else { w.chords = []; return }
            w.chords.removeAll { $0.at == letter }
            w.chords.append(.init(at: letter, name: name))
            w.chords.sort { $0.at < $1.at }
        }
        selection = nil
    }
}
