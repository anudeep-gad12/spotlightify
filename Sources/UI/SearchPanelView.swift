import AppKit
import SwiftUI

/// The popup as a guide map: land on the left is the song that's playing, water on the right
/// is search. One coastline divides them and redraws when you start or stop searching.
struct SearchPanelView: View {
    private enum FocusField: Hashable {
        case search
        case clientID
    }

    @ObservedObject var viewModel: SearchViewModel
    let lyricsViewModel: LyricsViewModel
    @ObservedObject var appearanceStore: AppearancePreferenceStore
    let onAppearanceChanged: (AppearancePreference) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focusedField: FocusField?
    /// The day land picked from the album art; dark mode deepens it.
    @State private var landBase: NSColor = ArtworkTint.defaultLand

    private var landColor: Color {
        Color(nsColor: colorScheme == .dark ? ArtworkTint.nightLand(from: landBase) : landBase)
    }

    var body: some View {
        let coast = isWorking ? SearchPanelLayout.workingCoast : SearchPanelLayout.listeningCoast

        ZStack(alignment: .topLeading) {
            Color.water

            CoastlineShape(coast)
                .fill(landColor)

            NowPlayingStage(
                state: viewModel.nowPlayingState,
                isLiked: viewModel.isLiked(nowPlayingTrackURI),
                isCompact: isWorking,
                isPresented: viewModel.isPresented,
                gatedTitle: gatedTitle,
                lyrics: lyricsViewModel,
                appearanceControls: { appearanceControls },
                onSeek: viewModel.requestSeek(to:),
                onToggleLike: toggleLikeNowPlaying,
                onTransport: viewModel.requestTransport
            )
            .padding(.top, 24)
            .padding(.leading, SearchPanelLayout.landPadding)
            .frame(width: SearchPanelLayout.landPadding + coast.landContentWidth, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: .top)
            // Content never shows past the coast, even mid-morph.
            .frame(width: SearchPanelLayout.cardWidth, alignment: .leading)
            .clipShape(CoastlineShape(coast))

            water
                .padding(.top, 24)
                .padding(.bottom, 20)
                .frame(width: coast.waterContentWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(x: coast.waterLeading)
        }
        .frame(width: SearchPanelLayout.cardWidth, height: SearchPanelLayout.cardHeight)
        .clipShape(.rect(cornerRadius: SearchPanelLayout.cornerRadius, style: .continuous))
        .background {
            // Keep the shadow independent of scrolling content and playback updates.
            RoundedRectangle(cornerRadius: SearchPanelLayout.cornerRadius, style: .continuous)
                .fill(Color.water)
                .shadow(color: Color.panelShadow.opacity(0.22), radius: 22, y: 10)
        }
        .animation(MapMotion.coast(reduceMotion: reduceMotion), value: isWorking)
        .animation(MapMotion.tint, value: landColor)
        .padding(SearchPanelLayout.windowInset)
        .frame(width: SearchPanelLayout.windowWidth, height: SearchPanelLayout.windowHeight)
        // The theme comes only from the panel window's appearance (SearchPanelController.applyAppearance).
        // A SwiftUI preferredColorScheme here would fight it, and never lets go when set back to System.
        .task(id: viewModel.isPresented ? nowPlayingArtworkURL : nil) {
            guard viewModel.isPresented else { return }
            await updateLandColor()
        }
        .onChange(of: nowPlayingSummary == nil) {
            if nowPlayingSummary == nil { landBase = ArtworkTint.defaultLand }
        }
        .onAppear {
            requestFocus()
        }
        .onChange(of: viewModel.focusRequestID) {
            requestFocus()
        }
    }

    // MARK: Water

    private var water: some View {
        VStack(alignment: .leading, spacing: 0) {
            waterHeader
            searchField
                .padding(.top, 20)

            if let message = viewModel.inlineMessage {
                inlineMessage(message)
                    .padding(.top, 16)
            }

            waterContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 28)

            if isWorking, !isSetupState {
                footer
                    .padding(.top, 16)
            }
        }
    }

    private var waterHeader: some View {
        HStack(spacing: 8) {
            if !isGatedState {
                modeSwitcher
            }

            Spacer(minLength: 8)

            Button {
                viewModel.requestOpenSpotify()
            } label: {
                if isWorking {
                    Label("Open Spotify", systemImage: "arrow.up.forward")
                        .labelStyle(.titleAndIcon)
                } else {
                    Image(systemName: "arrow.up.forward")
                        .accessibilityLabel("Open Spotify")
                }
            }
            .buttonStyle(OutlineCapsuleStyle())
            .fixedSize()
            .help("Open the Spotify desktop app")
        }
        .frame(height: 30)
    }

    private var modeSwitcher: some View {
        HStack(spacing: 6) {
            ForEach(SearchPanelMode.allCases) { mode in
                let selected = viewModel.activeMode == mode
                Button(mode.title) {
                    viewModel.setMode(mode)
                }
                .buttonStyle(OutlineCapsuleStyle(isActive: selected, showsOutline: false))
                .fixedSize()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .help("Tab switches between Search, Recent and Queue")
    }

    var appearanceControls: some View {
        HStack(spacing: 0) {
            ForEach(AppearancePreference.allCases, id: \.self) { preference in
                let selected = appearanceStore.preference == preference
                Button {
                    onAppearanceChanged(preference)
                } label: {
                    Image(systemName: preference.symbolName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(selected ? Color.water : Color.inkMuted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(selected ? Color.ink : Color.clear))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Theme: \(preference.title)")
                .accessibilityLabel("Theme: \(preference.title)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .overlay(Capsule(style: .circular).strokeBorder(Color.ink.opacity(0.55), lineWidth: 1.2))
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.ink)

            TextField(isWorking ? "Search songs, albums or artists" : "Search music", text: $viewModel.query)
                .textFieldStyle(.plain)
                .font(.system(size: 28, weight: .semibold))
                .tracking(-0.6)
                .foregroundStyle(Color.ink)
                .focused($focusedField, equals: .search)
                .disabled(isSetupState)

            if !viewModel.query.isEmpty {
                Button {
                    viewModel.query = ""
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.water)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.ink))
                }
                .buttonStyle(.plain)
                .disabled(isSetupState)
                .accessibilityLabel("Clear search")
            }
        }
        .frame(height: 54)
        .overlay(alignment: .bottom) {
            Capsule().fill(Color.ink).frame(height: 2)
        }
        .opacity(isSetupState ? 0.5 : 1)
    }

    private func inlineMessage(_ message: String) -> some View {
        let isError = viewModel.inlineMessageIsError
        return HStack(spacing: 10) {
            if viewModel.inlineMessageIsLoading {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.capsuleInk)
                    .frame(width: 16, height: 16)
            } else {
                Image(systemName: isError ? "exclamationmark" : "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.landWater)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.capsuleInk))
            }

            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.capsuleInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 6)
        .padding(.trailing, 16)
        .padding(.vertical, 6)
        .background(Capsule(style: .circular).fill(isError ? Color.coral : Color.landGreen))
    }

    // MARK: Content

    @ViewBuilder
    private var waterContent: some View {
        if case .setupRequired = viewModel.panelState {
            SetupView(viewModel: viewModel) {
                TextField("32-character Client ID", text: $viewModel.setupClientID)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.ink)
                    .focused($focusedField, equals: .clientID)
            }
        } else if case .authenticationRequired(let message) = viewModel.panelState {
            AuthenticationPrompt(viewModel: viewModel, message: message)
        } else if !isWorking {
            KeyLegend()
                .transition(.opacity)
        } else {
            resultsSurface
                .transition(.opacity)
        }
    }

    private var resultsSurface: some View {
        HStack(alignment: .top, spacing: 36) {
            // Songs stay in place while artists and albums drill down in the right column.
            VStack(alignment: .leading, spacing: 12) {
                ColumnHeader(title: sectionTitle, meta: sectionMetaText)
                listContent
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if showsBrowsePane {
                BrowsePane(viewModel: viewModel)
            }
        }
    }

    @ViewBuilder
    private var listContent: some View {
        switch viewModel.activeMode {
        case .search:
            searchContent
        case .recent:
            collectionContent(
                state: viewModel.recentState,
                loadingTitle: "Loading recent tracks",
                emptyTitle: "No recent tracks yet",
                emptySubtitle: "Play something in Spotify, then open this again."
            )
        case .queue:
            collectionContent(
                state: viewModel.queueState,
                loadingTitle: "Loading queue",
                emptyTitle: "Queue is empty",
                emptySubtitle: "Queue a track from search or recent tracks with ⌘↵."
            )
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        switch viewModel.panelState {
        case .helper:
            PanelEmptyState(title: "Search your music", subtitle: "Tracks, artists and albums in one place.")
        case .loading:
            PanelLoadingState(title: "", rows: 7, isCompact: showsBrowsePane)
        case .empty:
            PanelEmptyState(title: "No matches", subtitle: "Try a shorter phrase, or search by artist first.")
        case .error(let message):
            PanelEmptyState(title: "Something went wrong", subtitle: message, isError: true)
        case .results:
            if viewModel.searchTrackItems.isEmpty {
                PanelEmptyState(title: "No songs found", subtitle: "Artist and album matches are on the right.")
            } else {
                trackList(viewModel.searchTrackItems)
            }
        case .setupRequired, .authenticationRequired:
            EmptyView()
        }
    }

    @ViewBuilder
    private func collectionContent(
        state: TrackCollectionState,
        loadingTitle: String,
        emptyTitle: String,
        emptySubtitle: String
    ) -> some View {
        switch state {
        case .idle, .loading:
            PanelLoadingState(title: loadingTitle, rows: 7)
        case .loaded(let items):
            trackList(items)
        case .empty:
            PanelEmptyState(title: emptyTitle, subtitle: emptySubtitle)
        case .error(let message):
            PanelEmptyState(title: "Couldn’t load this view", subtitle: message, isError: true)
        }
    }

    private func trackList(_ items: [TrackListItem]) -> some View {
        let selectedIndex = viewModel.focus == .main ? viewModel.selectedIndex : nil
        return SelectableList(
            items: items,
            selectedIndex: selectedIndex,
            spacing: 4,
            onActivate: viewModel.activateMainItem(at:)
        ) { index, item in
            TrackListRow(
                item: item,
                index: index,
                isSelected: index == selectedIndex,
                isCompact: showsBrowsePane,
                isLiked: viewModel.isLiked(item.track.uri),
                isPlaying: item.track.uri == nowPlayingTrackURI
            )
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 22) {
            KeyboardHint(key: "↵", label: viewModel.focus == .browse ? "Open" : "Play")
            if viewModel.focus != .main {
                KeyboardHint(key: "⇧↵", label: "Play all")
            }
            KeyboardHint(key: "⌘↵", label: "Queue")
            KeyboardHint(key: "⌘L", label: "Like")
            if showsBrowsePane {
                KeyboardHint(key: "← →", label: "Columns")
            }
            Spacer(minLength: 0)
            KeyboardHint(key: "esc", label: "Close")
        }
    }

    // MARK: Derived

    /// Listening swells the land; anything that needs the water (typing, other modes, setup) floods it.
    private var isWorking: Bool {
        if isGatedState { return true }
        if viewModel.activeMode != .search { return true }
        if viewModel.panelState != .helper { return true }
        return !viewModel.query.isEmpty
    }

    private var showsBrowsePane: Bool {
        guard viewModel.activeMode == .search else { return false }
        switch viewModel.panelState {
        case .loading, .results, .empty:
            return true
        default:
            return false
        }
    }

    private var gatedTitle: String? {
        switch viewModel.panelState {
        case .setupRequired:
            return "Set up Spotify"
        case .authenticationRequired:
            return "Connect Spotify"
        default:
            return nil
        }
    }

    private var nowPlayingSummary: NowPlayingSummary? {
        if case .showing(let summary) = viewModel.nowPlayingState { return summary }
        return nil
    }

    private var nowPlayingTrackURI: String? {
        nowPlayingSummary?.trackURI
    }

    private var nowPlayingArtworkURL: URL? {
        nowPlayingSummary?.artworkURL
    }

    private func updateLandColor() async {
        // Keep the current land while art for a new track is still on its way.
        guard let url = nowPlayingArtworkURL else { return }
        let color = await ArtworkCache.shared.landColor(for: url)
        guard !Task.isCancelled else { return }
        landBase = color ?? ArtworkTint.defaultLand
    }

    private func toggleLikeNowPlaying() {
        guard let summary = nowPlayingSummary, let uri = summary.trackURI else { return }
        viewModel.toggleLike(uri: uri, name: summary.title)
    }

    private var sectionTitle: String {
        switch viewModel.activeMode {
        case .search:
            if case .error = viewModel.panelState { return "Error" }
            return "Songs"
        case .recent:
            return "Recent"
        case .queue:
            return "Queue"
        }
    }

    private var sectionMetaText: String {
        switch viewModel.activeMode {
        case .search:
            if let results = viewModel.searchResults {
                return "\(results.trackItems.count)"
            }
            return ""
        case .recent:
            if case .loaded(let items) = viewModel.recentState {
                return "Last \(items.count)"
            }
            return ""
        case .queue:
            if case .loaded(let items) = viewModel.queueState {
                let upcoming = max(0, items.count - 1)
                return upcoming == 1 ? "1 up next" : "\(upcoming) up next"
            }
            return ""
        }
    }

    private var isSetupState: Bool {
        viewModel.panelState == .setupRequired
    }

    /// Setup and sign-in hide the mode switcher and the now-playing transport.
    private var isGatedState: Bool {
        gatedTitle != nil
    }

    private func requestFocus() {
        DispatchQueue.main.async {
            focusedField = isSetupState ? .clientID : .search
        }
    }
}

/// The water's resting state: the keys, set like a guide map's legend.
private struct KeyLegend: View {
    private let entries: [(key: String, label: String)] = [
        ("↵", "Play the selected song"),
        ("⌘↵", "Add it to the queue"),
        ("⇧↵", "Play the whole album or artist"),
        ("← →", "Move between songs and albums"),
        ("⌘L", "Like the song"),
        ("⌘Y", "Lyrics on or off"),
        ("tab", "Search, Recent, Queue"),
        ("esc", "Back to work")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Start typing to search")
                .font(.system(size: 20, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(Color.ink)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(entries, id: \.key) { entry in
                    HStack(spacing: 12) {
                        KeyCap(entry.key)
                            .frame(width: 52, alignment: .leading)
                        Text(entry.label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
            }
        }
        .padding(.top, 6)
    }
}
