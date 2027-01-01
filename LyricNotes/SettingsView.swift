import GitrKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Settings.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(Prefs.self) private var prefs
    @State private var importing = false
    @State private var importMessage = ""
    @State private var exportFile: LibraryFile?

    var body: some View {
        @Bindable var prefs = prefs
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Settings").font(Theme.font(24, bold: true))
                Fieldset(legend: "Look") {
                    RadioRow(label: "Stage (dark)", selected: prefs.theme != "light") { prefs.theme = "dark" }
                    RadioRow(label: "Daylight (for outdoor gigs)", selected: prefs.theme == "light") { prefs.theme = "light" }
                }
                Fieldset(legend: "Song button size") {
                    Slider(value: Binding(get: { Double(prefs.tile) }, set: { prefs.tile = Int($0.rounded()) }), in: 1...4, step: 1)
                        .tint(Theme.accent)
                        .accessibilityLabel("Song button size")
                }
                Fieldset(legend: "Song order") {
                    RadioRow(label: "Across, left to right", selected: prefs.flow != "down") { prefs.flow = "across" }
                    RadioRow(label: "Down, top to bottom", selected: prefs.flow == "down") { prefs.flow = "down" }
                }
                Fieldset(legend: "Setlist numbers") {
                    CheckRow(label: "Show each song’s number in the set", isOn: $prefs.numbers)
                }
                Fieldset(legend: "Chords") {
                    CheckRow(label: "Show chords above the words", isOn: $prefs.showChords)
                }
                PedalSettings()
                Fieldset(legend: "Lyrics text") {
                    HStack {
                        Text("Size \(prefs.textSize) of \(TextSize.count)").font(Theme.font(18))
                        Spacer()
                        Button("−") { prefs.stepTextSize(-1) }.sn().disabled(prefs.textSize == 1).accessibilityLabel("Smaller text")
                        Button("+") { prefs.stepTextSize(1) }.sn().disabled(prefs.textSize == TextSize.count).accessibilityLabel("Bigger text")
                    }
                    ForEach(TextWeight.allCases, id: \.self) { w in
                        RadioRow(label: w.label, selected: prefs.weight == w) { prefs.weight = w }
                    }
                }
                Hint("Page-turner pedals and keyboards: Left and Right change songs, Up and Down scroll. They still work while the screen is locked.")
                Fieldset(legend: "iCloud sync") {
                    Hint(LibrarySync.shared.status)
                }
                Fieldset(legend: "Export and import") {
                    Hint("Export saves all your songs and setlists to one file. AirDrop it to a bandmate or save it to Files, then import it on the other device.")
                    HStack(spacing: 10) {
                        if let exportFile {
                            ShareLink(item: exportFile, preview: SharePreview(exportFile.name)) {
                                Text("Export library")
                            }.sn()
                        } else {
                            Button("Export library") {}.sn().disabled(true)
                        }
                        Button("Import from a file") { importing = true }.sn()
                    }.padding(.top, 4)
                    Hint("Importing updates songs you already have instead of duplicating them, and never deletes anything.")
                    if !importMessage.isEmpty { StatusNote(text: importMessage).padding(.top, 4) }
                }
                Hint("Sync is not a backup: deleting a song deletes it on all your devices. Export now and then to keep a copy.")
                HStack { Spacer(); Button("Done") { dismiss() }.sn(.primary) }
            }
            .foregroundStyle(Theme.ink)
            .padding(18)
        }
        // Settings is modal, so a snapshot taken on opening stays current; refreshed after an import.
        .onAppear { refreshExport() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    importMessage = try LibraryImport.run(data, into: context).summary
                    refreshExport()
                } catch {
                    importMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn’t read that file."
                }
            case .failure:
                importMessage = "Couldn’t read that file."
            }
        }
    }

    private func refreshExport() {
        guard let data = try? LibraryImport.export(from: context) else { exportFile = nil; return }
        exportFile = LibraryFile(data: data, name: LibraryImport.exportFileName())
    }
}

/// The library export as a file the share sheet can AirDrop, save to Files or attach to a message.
nonisolated struct LibraryFile: Transferable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: file.name)
            try file.data.write(to: url)
            return SentTransferredFile(url)
        }
    }
}

