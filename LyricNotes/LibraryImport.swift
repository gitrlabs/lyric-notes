import GitrKit
import Foundation
import SwiftData

/// LyricNotes' library file, for backups and for sharing with bandmates:
///
///     { "app": "LyricNotes", "formatVersion": 1,
///       "songs":    [{ "id", "title", "text" }],
///       "setlists": [{ "id", "venue", "town", "address", "date", "time", "songIds" }] }
///
/// Records are matched by `id`: an existing song or setlist is updated, a new one is added, and
/// nothing is deleted. Setlists keep `songIds` in the export's order.
enum LibraryImport {
    struct Export: Codable {
        var app: String?
        var formatVersion: Int?
        var exportedAt: String?
        var songs: [ExportSong]?
        var setlists: [ExportSetlist]?
    }

    struct ExportSong: Codable {
        var id: String
        var title: String?
        var text: String
    }

    struct ExportSetlist: Codable {
        var id: String
        var venue: String?
        var town: String?
        var address: String?
        var date: String?
        var time: String?
        var songIds: [String]?
    }

    struct Result: Equatable {
        var songsAdded = 0, songsUpdated = 0, setsAdded = 0, setsUpdated = 0

        var summary: String {
            func n(_ c: Int, _ one: String, _ many: String) -> String { "\(c) \(c == 1 ? one : many)" }
            let songs = songsAdded + songsUpdated, sets = setsAdded + setsUpdated
            return "Imported \(n(songs, "song", "songs")) and \(n(sets, "setlist", "setlists"))."
        }
    }

    enum ImportError: LocalizedError {
        case notAnExport
        case otherApp(String)
        case newerFormat(Int)

        var errorDescription: String? {
            switch self {
            case .notAnExport: "That file isn’t a LyricNotes export."
            case .otherApp(let app): "That file is from \(app), not LyricNotes."
            case .newerFormat(let v): "That export uses a newer format (version \(v)). Update the app, then try again."
            }
        }
    }

    static let appName = "LyricNotes"
    static let supportedVersion = 1

    static func decode(_ data: Data) throws -> Export {
        let export: Export
        do { export = try JSONDecoder().decode(Export.self, from: data) } catch { throw ImportError.notAnExport }
        if let v = export.formatVersion, v > supportedVersion { throw ImportError.newerFormat(v) }
        if let app = export.app, app != appName { throw ImportError.otherApp(app) }
        guard export.songs != nil || export.setlists != nil else { throw ImportError.notAnExport }
        return export
    }

    @discardableResult
    static func run(_ data: Data, into context: ModelContext) throws -> Result {
        let export = try decode(data)
        var result = Result()

        let existingSongs = (try? context.fetch(FetchDescriptor<Song>())) ?? []
        var songsById = Dictionary(existingSongs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for s in export.songs ?? [] where !s.id.isEmpty {
            let text = textWithTitle(s.text, fallback: s.title)
            if let song = songsById[s.id] {
                if song.text != text { song.setText(text) }
                result.songsUpdated += 1
            } else {
                let song = Song(text: text, id: s.id)
                context.insert(song)
                songsById[s.id] = song
                result.songsAdded += 1
            }
        }

        let existingSets = (try? context.fetch(FetchDescriptor<Setlist>())) ?? []
        let setsById = Dictionary(existingSets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for g in export.setlists ?? [] where !g.id.isEmpty {
            let venue = g.venue ?? "", town = g.town ?? "", address = g.address ?? ""
            let date = validDate(g.date), time = validTime(g.time)
            // Keep the playing order; drop repeats of the same song.
            var ids: [String] = []
            for id in g.songIds ?? [] where !ids.contains(id) { ids.append(id) }
            if let st = setsById[g.id] {
                st.venue = venue; st.town = town; st.address = address
                st.date = date; st.time = time; st.songIds = ids; st.updated = .now
                result.setsUpdated += 1
            } else {
                context.insert(Setlist(id: g.id, venue: venue, town: town, address: address, date: date, time: time, songIds: ids))
                result.setsAdded += 1
            }
        }

        try context.save()
        return result
    }

    /// Adds a `Title:` line from the export's title when the chart text has none.
    private static func textWithTitle(_ text: String, fallback: String?) -> String {
        let t = Lyrics(text).title
        guard t.isEmpty, let fallback = fallback?.trimmingCharacters(in: .whitespaces), !fallback.isEmpty else { return text }
        return "Title: \(fallback)\n" + text
    }

    private static func validDate(_ s: String?) -> String {
        guard let s, s.wholeMatch(of: #/\d{4}-\d{2}-\d{2}/#) != nil else { return "" }
        return s
    }

    private static func validTime(_ s: String?) -> String {
        guard let s, s.wholeMatch(of: #/\d{1,2}:\d{2}/#) != nil else { return "" }
        return s.count == 4 ? "0" + s : s
    }

    // MARK: Export

    /// The whole library as an export file: every song (in library order), and every setlist. `run` reads it back.
    static func export(from context: ModelContext, now: Date = .now) throws -> Data {
        let songs = try context.fetch(FetchDescriptor<Song>(sortBy: [SortDescriptor(\.order), SortDescriptor(\.title)]))
        let sets = try context.fetch(FetchDescriptor<Setlist>(sortBy: [SortDescriptor(\.date), SortDescriptor(\.time)]))

        let export = Export(
            app: appName,
            formatVersion: supportedVersion,
            exportedAt: ISO8601DateFormatter().string(from: now),
            songs: songs.map { ExportSong(id: $0.id, title: $0.title, text: $0.text) },
            setlists: sets.map {
                ExportSetlist(id: $0.id, venue: $0.venue, town: $0.town, address: $0.address,
                              date: $0.date, time: $0.time, songIds: $0.songIds)
            })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(export)
    }

    /// File name for an export made today, e.g. "LyricNotes 2026-12-05.json".
    static func exportFileName(now: Date = .now) -> String { "LyricNotes \(Gig.dayString(now)).json" }
}
