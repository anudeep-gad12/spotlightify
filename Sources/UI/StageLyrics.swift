import SwiftUI

/// Scrollable lyrics in both layouts. Click a timed line to jump there.
struct StageLyrics: View {
    @ObservedObject var viewModel: LyricsViewModel
    let summary: NowPlayingSummary
    let isCompact: Bool
    let isPresented: Bool
    let onSeek: @MainActor (Int) -> Void

    var body: some View {
        // Drop the scroll hierarchy on close. Reopening starts at the current line.
        if isPresented && viewModel.isEnabled {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            note("Finding lyrics…")
        case .loaded(let lyrics) where lyrics.isInstrumental:
            note("Instrumental")
        case .loaded(let lyrics) where lyrics.isSynced:
            PlaybackClock(summary: summary, isPresented: isPresented, nextChange: lyrics.nextHighlightChange) { position in
                let active = position.flatMap(lyrics.highlightedLine)
                SyncedColumn(lines: lyrics.lines, activeIndex: active, isCompact: isCompact, onSeek: onSeek)
                    .id(summary.trackURI ?? summary.title)
            }
        case .loaded(let lyrics):
            PlainColumn(lines: lyrics.lines, isCompact: isCompact)
                .id(summary.trackURI ?? summary.title)
        case .unavailable:
            note("No lyrics for this one")
        case .failed:
            HStack(spacing: 10) {
                note("Lyrics didn’t load")
                if let request = LyricsRequest(summary: summary) {
                    Button("Retry") {
                        Task { await viewModel.retry(request) }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .bold))
                    .underline()
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.landInk.opacity(0.7))
    }
}

/// Keep the sung line in the upper third unless the user is browsing.
private struct SyncedColumn: View {
    let lines: [LyricLine]
    let activeIndex: Int?
    let isCompact: Bool
    let onSeek: @MainActor (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBrowsing = false

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: isCompact ? 8 : 10) {
                        ForEach(lines) { line in
                            LyricRow(text: line.text, emphasis: emphasis(for: line.id), isCompact: isCompact)
                                .id(line.id)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    guard let time = line.timeMs else { return }
                                    isBrowsing = false
                                    if line.id == activeIndex { scroll(proxy, animated: true) }
                                    onSeek(time)
                                }
                                .help(line.timeMs.map { "Jump to \(PlaybackTime.format($0))" } ?? "")
                        }
                    }
                    .padding(.top, geometry.size.height * 0.2)
                    .padding(.bottom, geometry.size.height * 0.7)
                    .background {
                        LyricScrollObserver {
                            if !isBrowsing { isBrowsing = true }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .scrollIndicators(.hidden)
                .mask(Self.edgeFade)
                .onAppear { scroll(proxy, animated: false) }
                .onChange(of: activeIndex) {
                    if !isBrowsing { scroll(proxy, animated: true) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isBrowsing {
                        MapCapsule(
                            title: "Sync", symbol: "waveform", fill: .lilac,
                            help: "Return to the current lyric and resume auto-scroll"
                        ) {
                            isBrowsing = false
                            scroll(proxy, animated: true)
                        }
                        .padding(.bottom, 6)
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: activeIndex)
    }

    /// Where the sung line sits, as a fraction of the column height.
    private static let anchor: CGFloat = 0.3

    /// Fade at the viewport edges, not by distance from the current lyric.
    private static var edgeFade: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.12),
                .init(color: .black, location: 0.8),
                .init(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private func emphasis(for index: Int) -> LyricRow.Emphasis {
        guard let activeIndex else { return .upcoming }
        if index == activeIndex { return .active }
        return index < activeIndex ? .past : .upcoming
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let target = lines.indices.contains(activeIndex ?? 0) ? lines[activeIndex ?? 0].id : lines.first?.id else { return }
        if animated, !reduceMotion {
            withAnimation(.easeInOut(duration: 0.45)) {
                proxy.scrollTo(target, anchor: UnitPoint(x: 0, y: Self.anchor))
            }
        } else {
            proxy.scrollTo(target, anchor: UnitPoint(x: 0, y: Self.anchor))
        }
    }
}

/// AppKit reports user scrolling (including mouse wheels) separately from scrollTo.
private struct LyricScrollObserver: NSViewRepresentable {
    let onScroll: () -> Void

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onScroll = onScroll
    }

    final class ObserverView: NSView {
        var onScroll: (() -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self, name: NSScrollView.didLiveScrollNotification, object: nil)
            guard window != nil, let scrollView = enclosingScrollView else { return }
            center.addObserver(self, selector: #selector(didScroll), name: NSScrollView.didLiveScrollNotification, object: scrollView)
        }

        @objc private func didScroll(_ notification: Notification) { onScroll?() }
    }
}

private struct PlainColumn: View {
    let lines: [LyricLine]
    let isCompact: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(lines) { line in
                    LyricRow(text: line.text, emphasis: .plain, isCompact: isCompact)
                }
            }
            .padding(.vertical, 10)
        }
        .scrollIndicators(.hidden)
    }
}

private struct LyricRow: View {
    enum Emphasis {
        case active
        case past
        case upcoming
        case plain
    }

    let text: String
    let emphasis: Emphasis
    let isCompact: Bool

    var body: some View {
        Text(text.isEmpty ? "♪" : text)
            .font(.system(size: size, weight: emphasis == .active ? .bold : .semibold))
            .tracking(emphasis == .active ? (isCompact ? -0.3 : -0.6) : -0.2)
            .foregroundStyle(Color.landInk.opacity(opacity))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var size: CGFloat {
        if isCompact { return emphasis == .active ? 17 : 14 }
        switch emphasis {
        case .active: return 26
        case .plain: return 16
        case .past, .upcoming: return 18
        }
    }

    private var opacity: Double {
        switch emphasis {
        case .active: return 1
        case .past: return 0.62
        case .upcoming: return 0.74
        case .plain: return 0.85
        }
    }
}
