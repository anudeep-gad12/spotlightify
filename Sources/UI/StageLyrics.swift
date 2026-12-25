import SwiftUI

/// Lyrics on the land. Listening: a synced column with the sung line large and its neighbours
/// faded. Working: just the line being sung. Click a line to jump there.
struct StageLyrics: View {
    @ObservedObject var viewModel: LyricsViewModel
    let summary: NowPlayingSummary
    let isCompact: Bool
    let isPresented: Bool
    let onSeek: @MainActor (Int) -> Void

    var body: some View {
        if viewModel.isEnabled {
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
            PlaybackClock(interval: .milliseconds(100), isRunning: isPresented && summary.isPlaying) { now in
                let active = summary.progressMs(at: now).flatMap {
                    // Light up a line a touch early so it reads as on time.
                    lyrics.activeLineIndex(at: $0 + 250)
                }
                if isCompact {
                    CurrentLine(lines: lyrics.lines, activeIndex: active)
                } else {
                    SyncedColumn(lines: lyrics.lines, activeIndex: active, onSeek: onSeek)
                }
            }
            // Start fresh on opening, so the column is at the sung line instead of scrolling to it.
            .id(isPresented)
        case .loaded(let lyrics):
            if isCompact {
                note("Lyrics aren’t synced for this song")
            } else {
                PlainColumn(lines: lyrics.lines)
            }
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

/// The line being sung and the two after it, for the compact land.
private struct CurrentLine: View {
    let lines: [LyricLine]
    let activeIndex: Int?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let start = activeIndex ?? 0
        let upcoming = Array(lines.dropFirst(start + (activeIndex == nil ? 0 : 1)).prefix(2))

        VStack(alignment: .leading, spacing: 8) {
            Text(display(activeIndex.map { lines[$0].text }))
                .font(.system(size: 17, weight: .bold))
                .tracking(-0.3)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(upcoming) { line in
                Text(display(line.text))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.landInk.opacity(0.7))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .id(activeIndex ?? -1)
        .transition(.opacity.combined(with: .offset(y: 6)))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: activeIndex)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func display(_ text: String?) -> String {
        guard let text else { return "♪" }
        return text.isEmpty ? "♪" : text
    }
}

/// Synced lyrics for the swollen land, keeping the sung line in the upper third.
private struct SyncedColumn: View {
    let lines: [LyricLine]
    let activeIndex: Int?
    let onSeek: @MainActor (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            LyricRow(text: line.text, emphasis: emphasis(for: index))
                                .id(line.id)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if let time = line.timeMs { onSeek(time) }
                                }
                                .help(line.timeMs.map { "Jump to \(PlaybackTime.format($0))" } ?? "")
                        }
                    }
                    .padding(.top, geometry.size.height * 0.2)
                    .padding(.bottom, geometry.size.height * 0.7)
                }
                .scrollIndicators(.hidden)
                .onAppear { scroll(proxy, animated: false) }
                .onChange(of: activeIndex) { scroll(proxy, animated: true) }
            }
            .mask(Self.fade(height: geometry.size.height))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: activeIndex)
    }

    /// Where the sung line sits, as a fraction of the column height.
    private static let anchor: CGFloat = 0.3

    /// Fades the column's bottom edge. The top needs no mask: lines more than one behind the
    /// sung line are fully transparent (see `emphasis`), so nothing above it can peek through.
    private static func fade(height: CGFloat) -> LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0),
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
        if index == activeIndex - 1 { return .past }
        return index < activeIndex ? .gone : .upcoming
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

private struct PlainColumn: View {
    let lines: [LyricLine]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines) { line in
                    LyricRow(text: line.text, emphasis: .plain)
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
        /// Sung more than a line ago: kept in the scroll for seeking, but invisible.
        case gone
        case upcoming
        case plain
    }

    let text: String
    let emphasis: Emphasis

    var body: some View {
        Text(text.isEmpty ? "♪" : text)
            .font(.system(size: size, weight: emphasis == .active ? .bold : .semibold))
            .tracking(emphasis == .active ? -0.6 : -0.2)
            .foregroundStyle(Color.landInk.opacity(opacity))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var size: CGFloat {
        switch emphasis {
        case .active: return 26
        case .plain: return 16
        case .past, .gone, .upcoming: return 18
        }
    }

    private var opacity: Double {
        switch emphasis {
        case .active: return 1
        case .past: return 0.62
        case .gone: return 0
        case .upcoming: return 0.74
        case .plain: return 0.85
        }
    }
}
