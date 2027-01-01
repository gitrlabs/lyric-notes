import GitrKit
import SwiftUI

/// A song's lyrics on the song screen: title, artist and key, then sections with the words large,
/// chords above them, highlights, and who sings what.
struct LyricView: View {
    let text: String
    let fallbackTitle: String
    var position: Int?
    var scale: CGFloat = 1
    var weight = LyricWeight.bold
    var showChords = true

    var body: some View {
        let lyrics = Lyrics(text)
        VStack(alignment: .leading, spacing: 0) {
            (Text(position.map { "\($0). " } ?? "").foregroundStyle(Theme.label) + Text(lyrics.title.isEmpty ? fallbackTitle : lyrics.title))
                .font(Theme.font(33.6 * scale, bold: true))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .padding(.bottom, 3)
            if !lyrics.artist.isEmpty {
                Text(lyrics.artist).font(Theme.font(19.2 * scale)).foregroundStyle(Theme.dim).padding(.bottom, 8)
            }
            let chips = (lyrics.key.isEmpty ? [] : [("Key", lyrics.key)]) + lyrics.extra.map { ($0.key, $0.value) }
            if !chips.isEmpty {
                FlowLayout(spacing: 10, lineSpacing: 6) {
                    ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                        HStack(spacing: 5) {
                            Text(chip.0).font(Theme.font(18.4 * scale)).foregroundStyle(Theme.dim)
                            Text(chip.1).font(Theme.font(18.4 * scale, bold: true))
                        }
                        .padding(.horizontal, 10 * scale)
                        .padding(.vertical, 3 * scale)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 2))
                    }
                }
                .padding(.vertical, 8)
            }
            ForEach(Array(lyrics.sections.enumerated()), id: \.offset) { _, section in
                if !section.name.isEmpty {
                    Text(section.name)
                        .font(Theme.font(20.8 * scale, bold: true))
                        .foregroundStyle(Theme.label)
                        .padding(.top, 28 * scale)
                        .padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                    LyricBlockView(block: block, scale: scale, weight: weight, showChords: showChords)
                }
            }
            if lyrics.sections.isEmpty {
                Text("This song has no lyrics yet. Tap Edit to add them.")
                    .font(Theme.font(18)).foregroundStyle(Theme.dim).padding(.top, 32)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: 1100, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 40)
    }
}

struct LyricBlockView: View {
    let block: Lyrics.Block
    let scale: CGFloat
    let weight: LyricWeight
    let showChords: Bool

    var body: some View {
        switch block {
        case .blank:
            Color.clear.frame(height: 18 * scale)
        case .note(let text):
            Text(text)
                .font(Theme.font(20.8 * scale, italic: true))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 14 * scale)
                .overlay(alignment: .leading) { Rectangle().fill(Theme.accent).frame(width: 3) }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(.vertical, 7 * scale)
        case .line(let line):
            if !showChords && line.plain.isEmpty {
                EmptyView()   // a line of chords only
            } else {
                LyricLineView(line: line, size: LyricLineView.baseSize * scale, weight: weight, showChords: showChords)
                    .padding(.vertical, 3 * scale)
            }
        }
    }
}

/// One line of lyrics, wrapped word by word. In the editor's Mark up mode the words can be tapped.
struct LyricLineView: View {
    static let baseSize: CGFloat = 28

    let line: LyricLine
    let size: CGFloat
    var weight = LyricWeight.bold
    var showChords = true
    var selected: Set<Int> = []
    var onTap: ((Int) -> Void)?

    private var space: CGFloat { onTap == nil ? size * 0.27 : max(8, size * 0.3) }

    var body: some View {
        if onTap == nil, !line.hasMarks, !(showChords && line.hasChords) {
            // Plain lines are one Text: quicker to lay out, and read as a sentence by VoiceOver.
            Text(line.plain).font(Theme.font(size, bold: weight != .regular)).tracking(size * weight.spread).fixedSize(horizontal: false, vertical: true)
                .thickened(by: size * weight.spread, Theme.ink)
        } else {
            FlowLayout(spacing: space, lineSpacing: size * 0.12, alignment: .bottom) {
                ForEach(Array(line.words.enumerated()), id: \.offset) { i, word in
                    if showChords || onTap != nil || !word.text.isEmpty { cell(i, word) }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ i: Int, _ word: LyricWord) -> some View {
        let words = line.words
        let startsPart = word.part != nil && (i == 0 || words[i - 1].part != word.part)
        let joinsNext = i + 1 < words.count && words[i + 1].highlight == word.highlight && words[i + 1].part == word.part
        let content = HStack(alignment: .bottom, spacing: size * 0.15) {
            if startsPart, let part = word.part {
                Text(part.tag)
                    .font(Theme.font(size * 0.45, bold: true))
                    .foregroundStyle(Theme.label)
                    .padding(.horizontal, size * 0.14)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.label, lineWidth: 1.5))
                    .padding(.bottom, size * 0.22)
                    .accessibilityLabel(part.label)
            }
            wordText(word, joinsNext: joinsNext)
        }
        if let onTap {
            Button { onTap(i) } label: {
                content
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .frame(minWidth: 36, minHeight: 44, alignment: .bottom)
                    .background(selected.contains(i) ? Theme.line : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected.contains(i) ? Theme.ink : Theme.line, lineWidth: selected.contains(i) ? 3 : 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(describe(word))
            .accessibilityAddTraits(selected.contains(i) ? .isSelected : [])
        } else {
            content
        }
    }

    private func wordText(_ word: LyricWord, joinsNext: Bool) -> some View {
        // Marks run on under the space to the next word when that word has the same marks.
        let run = joinsNext && onTap == nil ? -space : 0
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(word.pieces.enumerated()), id: \.offset) { _, piece in
                VStack(alignment: .leading, spacing: 0) {
                    if (showChords || onTap != nil) && !piece.chords.isEmpty {
                        Text(piece.chords.joined(separator: " "))
                            .font(Theme.font(size * 0.66, bold: true))
                            .foregroundStyle(Theme.label)
                            .padding(.trailing, size * 0.16)
                    }
                    if !piece.text.isEmpty {
                        Text(piece.text)
                            .font(Theme.font(size, bold: weight != .regular || word.highlight || word.part != nil))
                            .tracking(size * weight.spread)
                            .foregroundStyle(color(word))
                            .thickened(by: size * weight.spread, color(word))
                    }
                }
                .fixedSize()
            }
        }
        .background(alignment: .bottom) {
            if word.highlight { Rectangle().fill(Theme.accent).frame(height: size * 1.2).padding(.trailing, run) }
        }
        .overlay(alignment: .bottom) {
            if word.part == .both { Rectangle().fill(word.highlight ? Theme.onAccent : Theme.label).frame(height: 2.5).padding(.trailing, run) }
        }
    }

    private func color(_ word: LyricWord) -> Color {
        if word.highlight { return Theme.onAccent }
        switch word.part {
        case .one: return Theme.label
        case .two: return Theme.dim
        default: return Theme.ink
        }
    }

    private func describe(_ word: LyricWord) -> String {
        var bits = [word.text.isEmpty ? "Chord" : word.text]
        bits += word.chords.map(\.name)
        if word.highlight { bits.append("highlighted") }
        if let p = word.part { bits.append(p.label) }
        return bits.joined(separator: ", ")
    }
}

private extension View {
    /// Widens letters by drawing them again slightly to each side, without changing the layout (the words' tracking makes room).
    @ViewBuilder func thickened(by d: CGFloat, _ color: Color) -> some View {
        if d > 0 { shadow(color: color, radius: 0, x: d).shadow(color: color, radius: 0, x: -d) } else { self }
    }
}
