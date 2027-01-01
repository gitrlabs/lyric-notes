import Testing
import Foundation
import SwiftData
import GitrKit
@testable import LyricNotes

@MainActor
struct LyricNotesTests {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer(for: Song.self, Setlist.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
    }

    // MARK: Classics

    @Test func classicsAreComplete() {
        let all = Classic.all
        #expect(all.count >= 20)
        #expect(Set(all.map(\.id)).count == all.count)
        for c in all {
            #expect(!c.author.isEmpty && !c.rights.isEmpty && c.source.hasPrefix("https://"), "\(c.title)")
            #expect(c.year > 1400 && c.year < 1930, "\(c.title)")
            let l = Lyrics(c.text)
            #expect(l.title == c.title, "\(c.title)")
            #expect(!l.artist.isEmpty, "\(c.title)")
            #expect(!l.sections.isEmpty && l.sections.allSatisfy { !$0.name.isEmpty && !$0.body.isEmpty }, "\(c.title)")
            // Nothing in the words is mistaken for a chord or a mark.
            for case .line(let line) in l.sections.flatMap(\.blocks) { #expect(!line.hasChords && !line.hasMarks, "\(c.title): \(line.plain)") }
        }
    }

    @Test func addingAClassicTwiceKeepsOneEditedCopy() throws {
        let context = try makeContext()
        let classic = try #require(Classic.all.first)
        let song = context.add(classic)
        song.setText(song.text + "\n[Tag]\nmine")
        #expect(context.add(classic).text.hasSuffix("mine"))
        #expect(try context.fetchCount(FetchDescriptor<Song>()) == 1)
    }

    // MARK: Library

    @Test func exportReadsBack() throws {
        let a = try makeContext(), b = try makeContext()
        a.insert(Song(text: "Title: One\n[Verse]\n{1:Hey} [G]==you==", id: "s1"))
        a.insert(Setlist(id: "g1", venue: "Hall", date: "2027-01-02", time: "20:00", songIds: ["s1"]))
        let data = try LibraryImport.export(from: a)
        #expect(try LibraryImport.run(data, into: b).songsAdded == 1)
        let again = try LibraryImport.run(data, into: b)
        #expect(again.songsAdded == 0 && again.songsUpdated == 1 && again.setsUpdated == 1)
        #expect(try b.fetch(FetchDescriptor<Song>()).map(\.text) == ["Title: One\n[Verse]\n{1:Hey} [G]==you=="])
        #expect(try b.fetch(FetchDescriptor<Setlist>()).first?.songIds == ["s1"])
    }

    @Test func otherAppsFilesAreRefused() throws {
        let context = try makeContext()
        #expect(throws: LibraryImport.ImportError.self) { try LibraryImport.run(Data(#"{"app":"Stage Notes","songs":[]}"#.utf8), into: context) }
        #expect(throws: LibraryImport.ImportError.self) { try LibraryImport.run(Data("hello".utf8), into: context) }
    }

    @Test func deletingASongRemovesItFromSetlists() throws {
        let context = try makeContext()
        let song = context.saveSong(text: "Title: One", existing: nil)
        let set = Setlist(venue: "Hall", date: "", songIds: [song.id, "other"])
        context.insert(set)
        context.deleteSong(song)
        #expect(set.songIds == ["other"])
    }

    // MARK: Editor

    @Test func pastingFillsANewSongThenAppends() {
        let m = EditorModel()
        m.load("", isNew: true)
        #expect(m.add(imported: "Title: Hi\nVerse 1:\nG\nHello there\n\nChorus\nLa la"))
        #expect(m.title == "Hi")
        #expect(m.sections.map(\.name) == ["Verse 1", "Chorus"])
        #expect(m.sections[0].body == "[G]Hello there")
        #expect(m.add(imported: "More words"))
        #expect(m.sections.count == 3)
        #expect(Lyrics(m.text).sections.map(\.name) == ["Verse 1", "Chorus", "Lyrics"])
        #expect(!m.add(imported: "  \n "))
    }

    @Test func marksWordsAcrossLines() {
        let m = EditorModel()
        m.load("Title: T\n[Verse]\none two three\n> note\nfour five", isNew: false)
        let id = m.sections[0].id
        m.tap(section: id, .init(line: 2, word: 0))
        m.tap(section: id, .init(line: 0, word: 1))
        m.toggleHighlight()
        #expect(m.sections[0].body == "one ==two three==\n> note\n==four== five")
        m.setPart(.two)
        #expect(m.sections[0].body == "one {2:==two three==}\n> note\n{2:==four==} five")
        m.setPart(.two)
        m.toggleHighlight()
        #expect(m.sections[0].body == "one two three\n> note\nfour five")
    }

    @Test func addsChangesAndRemovesChords() {
        let m = EditorModel()
        m.load("Title: T\n[Verse]\namazing grace", isNew: false)
        let id = m.sections[0].id
        func pick() { m.selection = nil; m.tap(section: id, .init(line: 0, word: 0)) }
        pick(); m.setChord("G", at: 1)
        #expect(m.sections[0].body == "a[G]mazing grace")
        pick(); m.setChord("C", at: 1)
        #expect(m.sections[0].body == "a[C]mazing grace")
        pick(); m.setChord(nil, at: 0)
        #expect(m.sections[0].body == "amazing grace")
    }

    @Test func numbersRepeatedSections() {
        let m = EditorModel()
        m.load("Title: T\n[Verse]\na", isNew: false)
        m.addSection(named: "Verse")
        m.addSection(named: "Bridge")
        #expect(m.sections.map(\.name) == ["Verse 1", "Verse 2", "Bridge"])
    }

    @Test func savedTextKeepsEverything() {
        let text = "Title: T\nArtist: A\nKey: G\nCapo: 2\n\nloose words\n\n[Verse 1]\nHey {1+2:[Am]you}\n\n> soft"
        let m = EditorModel()
        m.load(text, isNew: false)
        #expect(m.text == text)
        m.setRaw(true)
        m.setRaw(false)
        #expect(m.text == text)
    }

    @Test func readsTextFileEncodings() {
        #expect(EditorView.text(from: Data("héllo".utf8)) == "héllo")
        #expect(EditorView.text(from: "héllo".data(using: .windowsCP1252)!) == "héllo")
        #expect(EditorView.text(from: "héllo".data(using: .utf16)!) == "héllo")
        #expect(EditorView.text(from: Data([0x89, 0x50, 0, 1])) == nil)
    }

    @Test func templatesImport() throws {
        #expect(EditorView.templates.map(\.lastPathComponent) == ["Song Template.txt", "Song Example.txt"])
        let text = try EditorView.templates.map { try #require(EditorView.text(from: Data(contentsOf: $0))) }
        let blank = EditorModel(), example = EditorModel()
        #expect(blank.add(imported: text[0]))
        #expect(blank.title.isEmpty && blank.sections.map(\.name) == ["Intro", "Verse 1", "Chorus", "Verse 2", "Bridge", "Ending"])
        #expect(!blank.sections.contains { !$0.isEmpty })
        #expect(example.add(imported: text[1]))
        #expect(example.title == "Amazing Grace (example)" && example.key == "G" && example.sections.count == 3)
        #expect(example.sections[2].body.hasPrefix("[G]Through many dangers, [C]toils and [G]snares"))
    }

    @Test func textSizeStopsAtBothEnds() {
        let p = Prefs(), before = p.textSize
        defer { p.textSize = before }
        p.textSize = TextSize.standard
        #expect(p.scale == 1)
        for _ in 0..<9 { p.stepTextSize(1) }
        #expect(p.textSize == 5)
        for _ in 0..<9 { p.stepTextSize(-1) }
        #expect(p.textSize == 1)
        #expect(TextSize.scales == TextSize.scales.sorted())
        #expect(TextWeight.bolder.next == .regular)
    }

    @Test func syncKeepsTheNewestCopyOfASong() throws {
        let context = ModelContext(try ModelContainer(for: Song.self, Setlist.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)))
        let old = Song(text: "Title: Old", id: "s1"), new = Song(text: "Title: New", id: "s1"), other = Song(text: "Title: Other", id: "s2")
        old.updated = Date(timeIntervalSince1970: 1); new.updated = Date(timeIntervalSince1970: 2)
        for s in [new, old, other] { context.insert(s) }
        LibrarySync.tidy(context)
        #expect(Set(try context.fetch(FetchDescriptor<Song>()).map(\.title)) == ["New", "Other"])
    }
}
