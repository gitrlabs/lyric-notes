import GitrKit
import Foundation
import SwiftData

/// A song in the library. The same record as in StageNotes:
/// the whole song lives in `text` (see `Lyrics` in GitrKit), and `title` is derived from it.
@Model
final class Song {
    // iCloud sync needs a default for every property.
    var id: String = ""
    var title: String = ""
    var text: String = ""
    var order: Int = 0
    var updated: Date = Date.distantPast
    /// Tells two copies of the same record apart (see `LibrarySync.tidy`).
    var uid: String = ""

    init(text: String, id: String = Song.newID(), order: Int = 0) {
        self.id = id
        self.title = Song.title(of: text)
        self.text = text
        self.order = order
        self.updated = .now
        self.uid = UUID().uuidString
    }

    /// Replaces the chart text and keeps `title` in sync with its `Title:` header.
    func setText(_ newText: String) {
        text = newText
        title = Song.title(of: newText)
        updated = .now
    }

    var lyrics: Lyrics { Lyrics(text) }
    var artist: String? { let a = lyrics.artist; return a.isEmpty ? nil : a }

    /// The `Title:` line, or "Untitled".
    static func title(of text: String) -> String {
        let t = Lyrics(text).title
        return t.isEmpty ? "Untitled" : t
    }

    /// Prefix + base-36 timestamp + 5 random base-36 chars.
    static func newID(prefix: String = "s") -> String {
        let ms = Int(Date().timeIntervalSince1970 * 1000)
        let alphabet = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        let random = String((0..<5).map { _ in alphabet.randomElement()! })
        return prefix + String(ms, radix: 36) + random
    }
}

extension Song {
    /// A–Z by title, ignoring case and accents, with numbers compared by value.
    static func byTitle(_ a: Song, _ b: Song) -> Bool {
        a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
}
