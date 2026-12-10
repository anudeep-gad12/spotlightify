import SwiftUI

struct ColumnHeader: View {
    let title: String
    var meta: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(Color.ink)

            Spacer()

            if let meta, !meta.isEmpty {
                Text(meta)
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.inkMuted)
            }
        }
        .padding(.horizontal, 12)
    }
}

struct PanelEmptyState: View {
    let title: String
    let subtitle: String
    var isError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if isError {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.capsuleInk)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.coral))
                }
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Color.ink)
            }

            Text(subtitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }
}

struct PanelLoadingState: View {
    let title: String
    var rows = 5
    var isCompact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.inkMuted)
                    .padding(.horizontal, 12)
            }

            // A scroll view takes exactly the offered width, so placeholders can never widen the panel.
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(0..<rows, id: \.self) { index in
                        SkeletonTrackRow(index: index, isCompact: isCompact)
                    }
                }
            }
            .scrollDisabled(true)
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A key drawn as a small, quietly filled capsule.
struct KeyCap: View {
    let key: String

    init(_ key: String) {
        self.key = key
    }

    var body: some View {
        Text(key)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 7)
            .frame(minWidth: 24, minHeight: 20)
            .background(Capsule(style: .circular).fill(Color.ink.opacity(0.08)))
    }
}

struct KeyboardHint: View {
    let key: String
    let label: String

    var body: some View {
        HStack(spacing: 7) {
            KeyCap(key)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.inkMuted)
        }
    }
}

/// A scrolling list that keeps the selected row in view.
struct SelectableList<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let selectedIndex: Int?
    var spacing: CGFloat = 4
    let onActivate: @MainActor (Int) -> Void
    @ViewBuilder let row: @MainActor (Int, Item) -> Row

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: spacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        row(index, item)
                            .id(item.id)
                            .contentShape(Rectangle())
                            .onTapGesture { onActivate(index) }
                    }
                }
                .padding(.bottom, 2)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selectedIndex) {
                guard let selectedIndex, items.indices.contains(selectedIndex) else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.14)) {
                    proxy.scrollTo(items[selectedIndex].id, anchor: .center)
                }
            }
        }
    }
}

private struct LikedBadge: View {
    let isSelected: Bool
    var size: CGFloat = 11

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: size, weight: .bold))
            // Coral reads on water; on the yellow selection the heart turns ink.
            .foregroundStyle(isSelected ? Color.capsuleInk : Color.coral)
            .accessibilityLabel("Liked")
    }
}

/// Marks the song that's playing right now wherever it appears.
private struct PlayingBadge: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: "waveform")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(isSelected ? Color.capsuleInk : Color.ink)
            .accessibilityLabel("Now playing")
    }
}

struct TrackListRow: View {
    let item: TrackListItem
    let index: Int
    let isSelected: Bool
    var isCompact = false
    var isLiked = false
    var isPlaying = false

    private var track: SpotifyTrack {
        item.track
    }

    var body: some View {
        HStack(spacing: 12) {
            if !isCompact {
                Text(String(format: "%02d", index + 1))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .rowForeground(isSelected, muted: true)
                    .frame(width: 22, alignment: .leading)
            }

            ArtworkImage(url: track.artworkURL, size: 38, isCircular: true)

            VStack(alignment: .leading, spacing: 2) {
                Text(track.name)
                    .font(.system(size: 15, weight: .semibold))
                    .rowForeground(isSelected)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .rowForeground(isSelected, muted: true)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if isPlaying {
                PlayingBadge(isSelected: isSelected)
            }

            if isLiked {
                LikedBadge(isSelected: isSelected)
            }

            if let duration = track.durationMs {
                Text(PlaybackTime.format(duration))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .rowForeground(isSelected, muted: true)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .padding(.vertical, 7)
        .modifier(MapRowHighlight(isSelected: isSelected))
    }

    private var subtitle: String {
        guard let metadata = item.metadata, !isCompact else { return track.artistLine }
        return "\(track.artistLine) · \(metadata)"
    }
}

/// An artist or album that opens into a detail page.
struct BrowseRow: View {
    let title: String
    let subtitle: String
    let artworkURL: URL?
    var isCircular = false
    var placeholderSymbol = "opticaldisc"
    let isSelected: Bool

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 12) {
            ArtworkImage(
                url: artworkURL,
                size: 38,
                cornerRadius: 8,
                isCircular: isCircular,
                isLobe: !isCircular,
                placeholderSymbol: placeholderSymbol
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .rowForeground(isSelected)
                    .lineLimit(1)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .rowForeground(isSelected, muted: true)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "arrow.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(isSelected ? Color.landWater : Color.ink)
                .frame(width: 22, height: 22)
                .background(Circle().fill(isSelected ? Color.capsuleInk : Color.ink.opacity(0.08)))
                // The way in shows on the row you're on, not on every row.
                .opacity(isSelected || isHovered ? 1 : 0)
        }
        .padding(.leading, 6)
        .padding(.trailing, 7)
        .padding(.vertical, 7)
        .modifier(MapRowHighlight(isSelected: isSelected))
        .onHover { isHovered = $0 }
    }
}

extension BrowseRow {
    init(item: BrowseItem, isSelected: Bool) {
        switch item {
        case .artist(let artist):
            self.init(
                title: artist.name,
                subtitle: "Artist",
                artworkURL: artist.artworkURL,
                isCircular: true,
                placeholderSymbol: "person.fill",
                isSelected: isSelected
            )
        case .album(let album):
            let year = album.releaseYear.map { " · \($0)" } ?? ""
            self.init(
                title: album.name,
                subtitle: album.artistLine + year,
                artworkURL: album.artworkURL,
                isSelected: isSelected
            )
        }
    }

    /// An album on an artist page, where the artist name would be redundant.
    init(artistAlbum album: SpotifyAlbumItem, isSelected: Bool) {
        self.init(
            title: album.name,
            subtitle: album.summaryLine,
            artworkURL: album.artworkURL,
            isSelected: isSelected
        )
    }
}

struct AlbumTrackRow: View {
    let item: TrackListItem
    let index: Int
    let isSelected: Bool
    var isLiked = false

    private var track: SpotifyTrack {
        item.track
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .rowForeground(isSelected, muted: true)
                .frame(width: 20, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(track.name)
                    .font(.system(size: 13, weight: .semibold))
                    .rowForeground(isSelected)
                    .lineLimit(1)

                Text(track.artistLine)
                    .font(.system(size: 11, weight: .medium))
                    .rowForeground(isSelected, muted: true)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            if isLiked {
                LikedBadge(isSelected: isSelected, size: 10)
            }

            if let duration = track.durationMs {
                Text(PlaybackTime.format(duration))
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .rowForeground(isSelected, muted: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .modifier(MapRowHighlight(isSelected: isSelected))
    }
}

struct SkeletonTrackRow: View {
    let index: Int
    var isCompact = false

    var body: some View {
        HStack(spacing: 12) {
            if !isCompact {
                Capsule(style: .circular)
                    .fill(Color.ink.opacity(0.08))
                    .frame(width: 18, height: 8)
                    .frame(width: 22, alignment: .leading)
            }

            Circle()
                .fill(Color.ink.opacity(0.08))
                .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 7) {
                // Bars shrink to fit narrow columns instead of forcing their width.
                Capsule(style: .circular)
                    .fill(Color.ink.opacity(0.1))
                    .frame(maxWidth: CGFloat(isCompact ? 150 : 230) - CGFloat(index % 3) * 24)
                    .frame(height: 10)

                Capsule(style: .circular)
                    .fill(Color.ink.opacity(0.06))
                    .frame(maxWidth: isCompact ? 90 : 130)
                    .frame(height: 8)
            }
            .frame(maxWidth: isCompact ? 150 : 230, alignment: .leading)

            Spacer(minLength: 0)
        }
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .padding(.vertical, 5)
    }
}
