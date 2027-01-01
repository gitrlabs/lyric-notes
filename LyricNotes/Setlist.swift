import GitrKit
import Foundation
import SwiftData

/// A setlist for a gig. The same record as in StageNotes:
/// `{ id, venue, town, address, date, time, songIds[] }`, with `date` as `yyyy-MM-dd` and `time` as `HH:mm`.
@Model
final class Setlist {
    // iCloud sync needs a default for every property.
    var id: String = ""
    var venue: String = ""
    var town: String = ""
    var address: String = ""
    var date: String = ""
    var time: String = ""
    var songIds: [String] = []
    var updated: Date = Date.distantPast
    /// Tells two copies of the same record apart (see `LibrarySync.tidy`).
    var uid: String = ""

    init(id: String = Song.newID(prefix: "g"), venue: String, town: String = "", address: String = "", date: String, time: String = "", songIds: [String] = []) {
        self.id = id
        self.venue = venue
        self.town = town
        self.address = address
        self.date = date
        self.time = time
        self.songIds = songIds
        self.updated = .now
        self.uid = UUID().uuidString
    }
}

/// Date helpers.
enum Gig {
    static func dayString(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static var today: String { dayString(.now) }

    static func date(_ s: String) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func time(_ s: String) -> Date? {
        let p = s.split(separator: ":").compactMap { Int($0) }
        guard let h = p.first else { return nil }
        return Calendar.current.date(bySettingHour: h, minute: p.count > 1 ? p[1] : 0, second: 0, of: .now)
    }

    static func timeString(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func whenText(_ st: Setlist) -> String {
        var bits: [String] = []
        if let d = date(st.date) {
            let f = DateFormatter()
            f.setLocalizedDateFormatFromTemplate("EEEMMMdyyyy")
            bits.append(f.string(from: d))
        }
        if let t = time(st.time) {
            let f = DateFormatter()
            f.setLocalizedDateFormatFromTemplate("jmm")
            bits.append(f.string(from: t))
        }
        return bits.joined(separator: ", at ")
    }

    static func countdown(_ s: String) -> String {
        guard let d = date(s) else { return "" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: d).day ?? 0
        if days <= 0 { return "Tonight" }
        if days == 1 { return "Tomorrow" }
        return "In \(days) days"
    }

    static func sorted(_ sets: [Setlist]) -> (upcoming: [Setlist], past: [Setlist], undated: [Setlist]) {
        let today = today
        let key: (Setlist) -> String = { $0.date + "T" + ($0.time.isEmpty ? "00:00" : $0.time) }
        let upcoming = sets.filter { !$0.date.isEmpty && $0.date >= today }.sorted { key($0) < key($1) }
        let past = sets.filter { !$0.date.isEmpty && $0.date < today }.sorted { key($0) > key($1) }
        let undated = sets.filter { $0.date.isEmpty }
        return (upcoming, past, undated)
    }

    static func mapsURL(_ st: Setlist) -> URL? {
        let q = [st.venue, st.address, st.town].filter { !$0.isEmpty }.joined(separator: ", ")
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: q)]
        return c?.url
    }
}
