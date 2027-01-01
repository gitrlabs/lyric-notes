import GitrKit
import SwiftUI
import SwiftData
import UIKit

/// The hands-free song screen the lyrics, prev/next through the list or set,
/// − and + text size, how bold the words are, auto-scroll, a screen lock you hold to undo, and the screen kept awake.
struct SongView: View {
    @Environment(Router.self) private var router
    @Environment(Prefs.self) private var prefs
    @Query private var songs: [Song]
    @State private var speedIndex = 0
    @State private var locked = false
    @State private var holding = false
    @State private var lastSpeed = 1
    @State private var scrollCommand: ChartCommand?
    @State private var midi = MIDIPedals.shared

    static let speeds: [Double] = [0, 16, 30, 52]
    static let speedNames = ["Scroll", "Slow", "Medium", "Fast"]

    private func song(_ id: String?) -> Song? { id.flatMap { id in songs.first { $0.id == id } } }

    var body: some View {

        let ids = Set(songs.map(\.id))
        let list = router.nav.list.filter(ids.contains)
        let i = router.currentId.flatMap { list.firstIndex(of: $0) }
        let prev = i.flatMap { $0 > 0 ? song(list[$0 - 1]) : nil }
        let next = i.flatMap { $0 + 1 < list.count ? song(list[$0 + 1]) : nil }
        let current = song(router.currentId)
        GeometryReader { geo in
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    header(i: i, count: list.count, prev: prev, next: next)
                    if let current {
                        ChartScrollView(
                            speed: Self.speeds[speedIndex],
                            resetID: current.id,
                            keysActive: router.editing == nil && !router.showSettings,
                            contentKey: [
                                current.id, current.text, current.title,
                                "\(router.nav.fromSet && prefs.numbers ? i ?? -1 : -1)",
                                "\(prefs.scale)", "\(prefs.weight)", "\(prefs.showChords)",
                            ],
                            command: scrollCommand,
                            onEnd: { speedIndex = 0 },
                            onKey: { key in
                                if key == .prev { step(-1, list: list, i: i) } else if key == .next { step(1, list: list, i: i) }
                            }
                        ) {
                            LyricView(
                                text: current.text,
                                fallbackTitle: current.title,
                                position: router.nav.fromSet && prefs.numbers ? i.map { $0 + 1 } : nil,
                                scale: prefs.scale,
                                weight: prefs.weight,
                                showChords: prefs.showChords
                            )
                        }
                    } else {
                        Spacer()
                    }
                }
                .overlay { if locked { Color.clear.contentShape(Rectangle()) } }
                bottomBar(width: geo.size.width, list: list, i: i, prev: prev, next: next)
            }
        }
        .background(Theme.background)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: current == nil, initial: true) { _, missing in if missing { leave() } }
        .onChange(of: midi.event) { _, event in
            guard let event, router.editing == nil, !router.showSettings else { return }
            pedal(event.action)
        }
        .onChange(of: speedIndex) { _, s in if s > 0 { lastSpeed = s } }
    }

    private func header(i: Int?, count: Int, prev: Song?, next: Song?) -> some View {
        let fromSet = router.nav.fromSet
        return TopBar {
            HStack(spacing: 8) {
                Button(fromSet ? "Setlist" : "Songs") { leave() }.sn()
                if fromSet {
                    Button("Prev") { step(-1, i: i) }.sn().frame(minWidth: 88).disabled(prev == nil)
                }
                Text(i.map { "\($0 + 1) of \(count)" } ?? "")
                    .font(Theme.font(18, bold: true))
                    .foregroundStyle(Theme.dim)
                    .frame(maxWidth: .infinity)
                if fromSet {
                    Button("Next") { step(1, i: i) }.sn().frame(minWidth: 88).disabled(next == nil)
                } else {
                    Button("Edit") { router.editing = .init(songId: router.currentId) }.sn()
                }
            }
            .disabled(locked)
        }
    }

    private func bottomBar(width: CGFloat, list: [String], i: Int?, prev: Song?, next: Song?) -> some View {
        let narrow = width <= 560
        let gap: CGFloat = narrow ? 4.8 : 6.4
        let fr: [CGFloat] = [1.4, 0.75, 0.75, 1, 1, 1.05, 1.4]
        let unit = (width - 16 - gap * 6) / fr.reduce(0, +)
        let size: CGFloat = narrow ? 15.2 : 16.8
        func style(_ kind: ButtonKind = .normal) -> SNButtonStyle {
            SNButtonStyle(kind: kind, minHeight: 64, size: size, fill: true, hPad: 4, vPad: 4)
        }
        return HStack(spacing: gap) {
            Button { step(-1, i: i) } label: { navLabel("Prev", prev?.title) }
                .buttonStyle(style()).frame(width: unit * fr[0]).disabled(locked || prev == nil)
            Button("−") { prefs.stepTextSize(-1) }
                .buttonStyle(style()).frame(width: unit * fr[1]).disabled(locked || prefs.textSize == 1)
                .accessibilityLabel("Smaller text")
            Button("+") { prefs.stepTextSize(1) }
                .buttonStyle(style()).frame(width: unit * fr[2]).disabled(locked || prefs.textSize == Prefs.textScales.count)
                .accessibilityLabel("Bigger text")
            // Named for what a tap gives, like − and +, not for the weight showing now.
            Button(prefs.weight.next.label) { prefs.weight = prefs.weight.next }
                .buttonStyle(style()).frame(width: unit * fr[3]).disabled(locked)
                .accessibilityLabel("Change text to \(prefs.weight.next.label)")
            Button(Self.speedNames[speedIndex]) { speedIndex = (speedIndex + 1) % Self.speeds.count }
                .buttonStyle(style(speedIndex > 0 ? .primary : .normal)).frame(width: unit * fr[4]).disabled(locked)
            lockButton(size: size).frame(width: unit * fr[5])
            Button { step(1, i: i) } label: { navLabel("Next", next?.title) }
                .buttonStyle(style()).frame(width: unit * fr[6]).disabled(locked || next == nil)
        }
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .padding(8)
        .background(Theme.background)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func navLabel(_ title: String, _ song: String?) -> some View {
        VStack(spacing: 1) {
            Text(title)
            Text(song ?? " ").font(Theme.font(12.8)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.tail)
        }
    }

    /// Tap to lock; when locked, hold for 0.9 s to unlock (a bar fills along the bottom).
    private func lockButton(size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return Text(locked ? "Hold to unlock" : "Lock")
            .font(Theme.font(size, bold: true))
            .multilineTextAlignment(.center)
            .foregroundStyle(locked ? .white : Theme.ink)
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(locked ? Theme.danger : Theme.panel, in: shape)
            .overlay(alignment: .bottomLeading) {
                GeometryReader { g in
                    Rectangle().fill(.white).frame(width: holding ? g.size.width : 0, height: 5)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(locked ? Theme.danger : Theme.line, lineWidth: 2))
            .contentShape(shape)
            .onTapGesture { if !locked { lock(true) } }
            .onLongPressGesture(minimumDuration: 0.9) {
                if locked { lock(false) }
            } onPressingChanged: { pressing in
                withAnimation(pressing && locked ? .linear(duration: 0.9) : nil) { holding = pressing && locked }
            }
            .accessibilityElement()
            .accessibilityLabel(locked ? "Hold to unlock" : "Lock")
            .accessibilityAddTraits(locked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { lock(!locked) }
    }

    /// MIDI pedals work even while the screen is locked, like the keyboard.
    private func pedal(_ action: PedalAction) {
        switch action {
        case .previousSong: step(-1, i: currentIndex)
        case .nextSong: step(1, i: currentIndex)
        case .scrollDown: scrollCommand = ChartCommand(key: .pageDown)
        case .scrollUp: scrollCommand = ChartCommand(key: .pageUp)
        case .autoScroll: speedIndex = speedIndex == 0 ? lastSpeed : 0
        }
    }

    private var currentIndex: Int? {
        let ids = Set(songs.map(\.id))
        return router.currentId.flatMap { router.nav.list.filter(ids.contains).firstIndex(of: $0) }
    }

    private func lock(_ on: Bool) {
        locked = on
        holding = false
    }

    private func step(_ d: Int, i: Int?) {
        let ids = Set(songs.map(\.id))
        step(d, list: router.nav.list.filter(ids.contains), i: i)
    }

    private func step(_ d: Int, list: [String], i: Int?) {
        guard let i, list.indices.contains(i + d) else { return }
        speedIndex = 0
        router.currentId = list[i + d]
    }

    private func leave() {
        speedIndex = 0
        locked = false
        router.goBack()
    }
}
