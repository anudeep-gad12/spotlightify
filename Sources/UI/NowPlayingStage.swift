import SwiftUI

/// The land side of the map: the song that's playing, its lyrics, and transport.
/// Swells across the panel while listening; compacts into a narrow headland while you search.
struct NowPlayingStage<AppearanceControls: View>: View {
    let state: NowPlayingState
    let isLiked: Bool
    let isCompact: Bool
    /// The seek bar and lyrics only follow the song while the panel is on screen.
    let isPresented: Bool
    /// Setup and sign-in take over the land with a short explanation.
    let gatedTitle: String?
    @ObservedObject var lyrics: LyricsViewModel
    /// The theme switch sits on the land, where the header has room for it at every coast.
    @ViewBuilder let appearanceControls: () -> AppearanceControls
    let onSeek: @MainActor (Int) -> Void
    let onToggleLike: @MainActor () -> Void
    let onTransport: @MainActor (SearchViewModel.TransportAction) -> Void

    private var summary: NowPlayingSummary? {
        if case .showing(let summary) = state { return summary }
        return nil
    }

    private var lyricsRequest: LyricsRequest? {
        guard isPresented, lyrics.isEnabled, gatedTitle == nil else { return nil }
        return summary.flatMap(LyricsRequest.init(summary:))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Group {
                if let gatedTitle {
                    message(title: "Music without leaving your work", subtitle: "\(gatedTitle) on the right, then press ⌘⇧Space from any app to search, play and queue.")
                } else if let summary {
                    if isCompact {
                        compactPlaying(summary)
                    } else {
                        expandedPlaying(summary)
                    }
                } else if state == .loading {
                    message(title: "Tuning in", subtitle: "Checking what Spotify is playing.")
                } else {
                    message(title: "Nothing playing", subtitle: "Search for a song and it lands here.")
                }
            }
            .transition(.opacity)
        }
        .foregroundStyle(Color.landInk)
        .task(id: lyricsRequest?.id) {
            guard let lyricsRequest else { return }
            await lyrics.load(lyricsRequest)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 9) {
            Image("LogoMark")
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 22, height: 22)
                .accessibilityHidden(true)

            Text("Spotlightify")
                .font(.system(size: 15, weight: .bold))
                .tracking(-0.3)
                .fixedSize()

            Spacer(minLength: 8)
                .frame(maxHeight: .infinity)
                .overlay { WindowDragRegion() }

            appearanceControls()
        }
        .frame(height: 30)
        .help("Drag to move Spotlightify")
    }

    // MARK: Listening

    private func expandedPlaying(_ summary: NowPlayingSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkImage(
                url: isPresented ? summary.artworkURL : nil,
                size: 132,
                isLobe: true,
                placeholderFill: Color.landInk.opacity(0.1),
                placeholderInk: Color.landInk.opacity(0.55)
            )
            .padding(.top, 22)

            Text(summary.title)
                .font(.system(size: 76, weight: .heavy))
                .tracking(-3)
                // One line, scaled to fit: a wrapped title would fall back to loose default leading.
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.top, 16)

            Text(metaLine(summary))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.landInk.opacity(0.78))
                .lineLimit(1)
                .padding(.top, 6)

            StageLyrics(viewModel: lyrics, summary: summary, isCompact: false, isPresented: isPresented, onSeek: onSeek)
                .padding(.top, 18)
                .frame(maxHeight: .infinity, alignment: .top)

            transport(summary)
                .padding(.bottom, 26)
        }
    }

    // MARK: Working

    private func compactPlaying(_ summary: NowPlayingSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkImage(
                url: isPresented ? summary.artworkURL : nil,
                size: 92,
                isLobe: true,
                placeholderFill: Color.landInk.opacity(0.1),
                placeholderInk: Color.landInk.opacity(0.55)
            )
            .padding(.top, 20)

            Text(summary.title)
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.8)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .padding(.top, 14)

            Text(metaLine(summary))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.landInk.opacity(0.78))
                .lineLimit(2)
                .padding(.top, 4)

            StageLyrics(viewModel: lyrics, summary: summary, isCompact: true, isPresented: isPresented, onSeek: onSeek)
                .padding(.top, 16)
                .padding(.bottom, 12)
                .frame(maxHeight: .infinity, alignment: .top)

            transport(summary)
                .padding(.bottom, 24)
        }
    }

    // MARK: Transport

    private func transport(_ summary: NowPlayingSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PlaybackClock(summary: summary, isPresented: isPresented, nextChange: { position in
                let nextSecond = position - position % 1_000 + 1_000
                return min(nextSecond, summary.durationMs ?? nextSecond)
            }) { position in
                LandSeekBar(
                    positionMs: position,
                    durationMs: summary.durationMs,
                    onSeek: onSeek
                )
            }

            HStack(spacing: 8) {
                MapChipButton(symbol: "backward.fill", help: "Previous (⌃⌥B)", size: 34) { onTransport(.previous) }

                MapCapsule(
                    title: isCompact ? nil : (summary.isPlaying ? "Playing" : "Paused"),
                    symbol: summary.isPlaying ? "pause.fill" : "play.fill",
                    fill: .sun,
                    isLive: summary.isPlaying,
                    help: summary.isPlaying ? "Pause (⌃⌥P)" : "Play (⌃⌥P)"
                ) { onTransport(.playPause) }

                MapChipButton(symbol: "forward.fill", help: "Next (⌃⌥N)", size: 34) { onTransport(.next) }

                Spacer(minLength: 4)

                if summary.trackURI != nil {
                    MapCapsule(
                        title: isCompact ? nil : (isLiked ? "Liked" : "Like"),
                        symbol: isLiked ? "heart.fill" : "heart",
                        fill: .coral,
                        isLive: isLiked,
                        help: isLiked ? "Remove from Liked Songs (⌘L)" : "Add to Liked Songs (⌘L)",
                        action: onToggleLike
                    )
                }

                MapCapsule(
                    title: isCompact ? nil : "Lyrics",
                    symbol: "quote.bubble.fill",
                    fill: .lilac,
                    isLive: lyrics.isEnabled,
                    help: lyrics.isEnabled ? "Hide lyrics (⌘Y)" : "Show lyrics (⌘Y)",
                    action: lyrics.toggleEnabled
                )
            }
        }
    }

    // MARK: Pieces

    private func metaLine(_ summary: NowPlayingSummary) -> String {
        let device = summary.deviceName.map { " · on \($0)" } ?? ""
        return summary.artistLine + device
    }

    private func message(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Spacer(minLength: 0)
            Text(title)
                .font(.system(size: isCompact ? 28 : 76, weight: isCompact ? .bold : .heavy))
                .tracking(isCompact ? -0.8 : -3)
                .lineLimit(isCompact ? 3 : 1)
                .minimumScaleFactor(isCompact ? 0.8 : 0.4)
            Text(subtitle)
                .font(.system(size: isCompact ? 13 : 15, weight: .semibold))
                .foregroundStyle(Color.landInk.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Playback clock

/// Sleep until the next visible change instead of polling. A new sample or seek
/// changes the deadline, so SwiftUI cancels the old sleep and re-aligns it.
struct PlaybackClock<Content: View>: View {
    let summary: NowPlayingSummary
    let isPresented: Bool
    let nextChange: (Int) -> Int?
    @ViewBuilder let content: (Int?) -> Content

    @State private var tick = 0

    var body: some View {
        let _ = tick
        let position = summary.progressMs(at: Date())
        let deadline = isPresented ? position.flatMap {
            summary.nextDisplayUpdate(at: $0, nextChange: nextChange)
        } : nil
        content(position)
            .task(id: deadline) {
                guard let deadline else { return }
                // Round beyond the millisecond boundary used by progressMs(at:).
                let delay = max(0, deadline.timeIntervalSinceNow) + 0.001
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                tick += 1
            }
    }
}

// MARK: - Seek bar

/// Ink on land: a thin track that thickens under the pointer, drag or click to seek.
private struct LandSeekBar: View {
    let positionMs: Int?
    let durationMs: Int?
    let onSeek: @MainActor (Int) -> Void

    @State private var previewFraction: CGFloat?
    @State private var isHovered = false
    @State private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progressFraction: CGFloat? {
        guard let positionMs, let durationMs, durationMs > 0 else { return nil }
        return min(max(CGFloat(positionMs) / CGFloat(durationMs), 0), 1)
    }

    var body: some View {
        let displayedFraction = previewFraction ?? progressFraction ?? 0
        let displayedPositionMs = previewFraction.flatMap { fraction in
            durationMs.map { Int(CGFloat($0) * fraction) }
        } ?? positionMs

        HStack(spacing: 10) {
            Text(PlaybackTime.format(displayedPositionMs))
                .frame(width: 36, alignment: .leading)

            GeometryReader { geometry in
                let width = geometry.size.width
                let expanded = isHovered || isDragging
                let progressWidth = width * displayedFraction

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.landInk.opacity(0.18))
                        .frame(height: expanded ? 6 : 4)

                    Capsule(style: .continuous)
                        .fill(Color.landInk)
                        .frame(width: max(progressFraction == nil ? 0 : 4, progressWidth), height: expanded ? 6 : 4)

                    if progressFraction != nil, expanded {
                        Circle()
                            .fill(Color.landInk)
                            .frame(width: 14, height: 14)
                            .offset(x: min(max(progressWidth - 7, 0), max(0, width - 14)))
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { hovering in
                    withAnimation(MapMotion.quick(reduceMotion: reduceMotion)) { isHovered = hovering }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard durationMs != nil, width > 0 else { return }
                            isDragging = true
                            previewFraction = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { value in
                            defer {
                                isDragging = false
                                previewFraction = nil
                            }
                            guard let durationMs, width > 0 else { return }
                            onSeek(Int(CGFloat(durationMs) * min(max(value.location.x / width, 0), 1)))
                        }
                )
            }
            .frame(height: 18)

            Text(PlaybackTime.format(durationMs))
                .frame(width: 36, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .semibold).monospacedDigit())
        .foregroundStyle(Color.landInk.opacity(0.78))
        .frame(height: 18)
        .help(durationMs == nil ? "Playback position unavailable" : "Click or drag to seek")
    }
}
