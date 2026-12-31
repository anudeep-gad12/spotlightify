import Foundation

enum NowPlayingState: Equatable {
    case hidden
    case loading
    case showing(NowPlayingSummary)
}

/// The last broadcast from the local Spotify app and when it arrived.
struct LocalPlayerEvent: Equatable {
    let event: SpotifyPlayerEvent
    let receivedAt: Date
}

struct NowPlayingSummary: Equatable {
    let trackURI: String?
    let title: String
    let artistLine: String
    let artworkURL: URL?
    let isPlaying: Bool
    let deviceName: String?
    let progressMs: Int?
    let durationMs: Int?
    /// When `progressMs` was measured, so the position can advance locally between API reads.
    let sampledAt: Date

    /// The playback position at `date`, counting forward from the last sample while playing.
    func progressMs(at date: Date) -> Int? {
        guard let progressMs else { return nil }
        guard isPlaying else { return progressMs }
        let elapsedMs = max(0, Int(date.timeIntervalSince(sampledAt) * 1_000))
        let live = progressMs + elapsedMs
        return durationMs.map { min(live, $0) } ?? live
    }

    func progressFraction(at date: Date) -> Double? {
        guard let position = progressMs(at: date), let durationMs, durationMs > 0 else { return nil }
        return min(max(Double(position) / Double(durationMs), 0), 1)
    }

    func remainingMs(at date: Date) -> Int? {
        guard let position = progressMs(at: date), let durationMs else { return nil }
        return max(0, durationMs - position)
    }

    func nextDisplayUpdate(at position: Int, nextChange: (Int) -> Int?) -> Date? {
        guard isPlaying, let progressMs, let next = nextChange(position),
              next > position, next <= (durationMs ?? .max) else { return nil }
        return sampledAt.addingTimeInterval(Double(next - progressMs) / 1_000)
    }

    func with(isPlaying: Bool? = nil, progressMs: Int?, sampledAt: Date) -> NowPlayingSummary {
        NowPlayingSummary(
            trackURI: trackURI,
            title: title,
            artistLine: artistLine,
            artworkURL: artworkURL,
            isPlaying: isPlaying ?? self.isPlaying,
            deviceName: deviceName,
            progressMs: progressMs,
            durationMs: durationMs,
            sampledAt: sampledAt
        )
    }
}

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var query = "" {
        didSet {
            if !query.isEmpty {
                activeMode = .search
                clearMessage()
            }
            startDebouncedSearch(for: query)
        }
    }
    @Published private(set) var activeMode: SearchPanelMode = .search
    @Published private(set) var focus: SearchFocus = .main
    /// Selection in the main list: songs in search mode, or the Recent / Queue list.
    @Published private(set) var selectedIndex = 0
    /// Selection in the artists + albums column.
    @Published private(set) var browseIndex = 0
    /// The album / artist pages opened from the browse column, innermost last.
    @Published private(set) var detailStack: [DetailEntry] = []
    @Published private(set) var panelState: SearchPanelState = .helper
    @Published private(set) var recentState: TrackCollectionState = .idle
    @Published private(set) var queueState: TrackCollectionState = .idle
    @Published private(set) var inlineMessage: String?
    @Published private(set) var inlineMessageIsError = false
    @Published private(set) var inlineMessageIsLoading = false
    @Published private(set) var loginInProgress = false
    @Published private(set) var focusRequestID = UUID()
    @Published private(set) var nowPlayingState: NowPlayingState = .hidden {
        didSet { nowPlayingStateDidChange(from: oldValue) }
    }
    var nowPlayingRefreshInProgress: Bool { nowPlayingTask != nil }
    /// Known Liked Songs membership by track URI. Missing means "not checked yet".
    @Published private(set) var likedTrackURIs: [String: Bool] = [:]
    /// Whether the panel is on screen. While it isn't, nothing in it should keep updating.
    @Published private(set) var isPresented = false
    @Published var setupClientID = ""
    @Published var hasSavedClientID = false

    var onPlayRequested: ((PlaybackTarget, String) async -> Void)?
    var onQueueRequested: (([String], String) async -> Void)?
    var onSeekRequested: ((Int) async -> Void)?
    var onTransportRequested: ((TransportAction) -> Void)?
    var onLoginRequested: (() -> Void)?
    var onSaveClientIDRequested: ((String) -> Void)?
    var onClearConfigurationRequested: (() -> Void)?
    var onOpenSpotifyRequested: (() -> Void)?
    var onNowPlayingChanged: ((NowPlayingSummary?) -> Void)?
    var isSpotifyConfigured: (() -> Bool)?
    var currentConfiguredClientID: (() -> String)?

    let redirectURI: String
    private let apiClient: SpotifyAPIClient
    private let debounceDelay: Duration
    private var searchCache = ResponseCache<String, SearchResults>(capacity: 40, timeToLive: 5 * 60)
    private var searchTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var presentationTask: Task<Void, Never>?
    private var nowPlayingTask: Task<Void, Never>?
    private var playbackReadAt: ContinuousClock.Instant?
    private var recentReadAt: ContinuousClock.Instant?
    private var likedChecks: [String: Task<Void, Never>] = [:]
    private var trackEndRefreshTask: Task<Void, Never>?
    private var lastPlayerEvent: LocalPlayerEvent?
    /// How long a local broadcast outranks a disagreeing Web API read.
    nonisolated static let localEventTrustWindow: TimeInterval = 6
    private static let staleRefreshAttempts = 4
    private static let staleRefreshDelay: Duration = .milliseconds(750)
    /// When the shown position last came from something fresher than the Web API: a seek we
    /// sent, or a broadcast from the desktop app. API reads right after that often still carry
    /// the old position, so for a few seconds they don't get to move it.
    private var trustedPositionAt: Date?
    nonisolated static let positionTrustWindow: TimeInterval = 4
    /// Roughly how long Spotify takes to act on a seek, so the bar holds still until then.
    private static let expectedSeekDelay: TimeInterval = 0.3
    private var lastRequestedSeekMs: Int?
    private var recentTask: Task<Void, Never>?
    private var queueTask: Task<Void, Never>?
    private var messageClearTask: Task<Void, Never>?
    private var pendingSelectionOffset = 0
    /// Set once Spotify says the token lacks library scopes, to stop asking until the user reconnects.
    private var libraryAccessDenied = false

    init(apiClient: SpotifyAPIClient, redirectURI: String, debounceDelay: Duration = .milliseconds(250)) {
        self.apiClient = apiClient
        self.redirectURI = redirectURI
        self.debounceDelay = debounceDelay
    }

    // MARK: Derived state

    var searchResults: SearchResults? {
        guard activeMode == .search, case .results(let results) = panelState else { return nil }
        return results
    }

    var searchTrackItems: [TrackListItem] {
        searchResults?.trackItems ?? []
    }

    var browseItems: [BrowseItem] {
        searchResults?.browseItems ?? []
    }

    var currentDetail: DetailEntry? {
        detailStack.last
    }

    var hasSelection: Bool {
        selectionCount > 0
    }

    var canHandleSelectionMovement: Bool {
        hasSelection || focusedListIsLoading
    }

    var canMoveRight: Bool {
        guard searchResults != nil else { return false }
        switch focus {
        case .main:
            return !detailStack.isEmpty || !browseItems.isEmpty
        case .browse:
            return browseItems.indices.contains(browseIndex)
        case .detail:
            return selectedDetailAlbum != nil
        }
    }

    var canMoveLeft: Bool {
        switch focus {
        case .main:
            return false
        case .browse:
            return !searchTrackItems.isEmpty
        case .detail:
            return true
        }
    }

    var canSwitchModes: Bool {
        switch panelState {
        case .setupRequired, .authenticationRequired:
            return false
        default:
            return true
        }
    }

    func isLiked(_ uri: String?) -> Bool {
        guard let uri else { return false }
        return likedTrackURIs[uri] == true
    }

    // MARK: Presentation

    func setPresented(_ presented: Bool) {
        guard isPresented != presented else { return }
        isPresented = presented
        if !presented { presentationTask?.cancel() }
    }

    func prepareForPresentation() {
        presentationTask?.cancel()
        if inlineMessage != nil { clearMessage() }
        debounceTask?.cancel()
        searchTask?.cancel()
        queueTask?.cancel()
        if queueState != .idle { queueState = .idle }
        if activeMode == .recent { resetSelection() }

        guard isSpotifyConfigured?() != false else {
            nowPlayingState = .hidden
            presentSetup(clientID: currentConfiguredClientID?() ?? "", hasSavedClientID: hasSavedClientID)
            return
        }

        presentationTask = Task {
            let authorizationState = await apiClient.authorizationStateForSearch()
            guard !Task.isCancelled else { return }

            switch authorizationState {
            case .requiresInteractiveLogin:
                showAuthenticationRequired("Sign in to Spotify to search.")
            case .interactiveLoginInProgress:
                showAuthenticationRequired("Finish Spotify login in the browser.")
            case .ready:
                if !canShowNowPlaying { panelState = .helper }
                refreshPlaybackOnOpen()
                switch activeMode {
                case .search:
                    if query.isEmpty {
                        if panelState != .helper {
                            resetSelection()
                            panelState = .helper
                        }
                    } else {
                        performSearch(for: query)
                    }
                case .recent:
                    fetchRecentTracks()
                case .queue:
                    fetchQueue(force: false)
                }
            }
        }
    }

    func setMode(_ mode: SearchPanelMode) {
        guard activeMode != mode else { return }
        activeMode = mode
        resetSelection()
        clearMessage()

        switch mode {
        case .search:
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                panelState = isSpotifyConfigured?() == false ? .setupRequired : .helper
            } else {
                performSearch(for: query)
            }
        case .recent:
            fetchRecentTracks()
        case .queue:
            fetchQueue(force: false)
        }
    }

    func cycleMode(backwards: Bool = false) {
        let modes = SearchPanelMode.allCases
        guard let currentIndex = modes.firstIndex(of: activeMode) else {
            setMode(.search)
            return
        }

        let offset = backwards ? modes.count - 1 : 1
        setMode(modes[(currentIndex + offset) % modes.count])
    }

    // MARK: Keyboard navigation

    func moveSelection(by offset: Int) {
        let count = selectionCount
        guard count > 0 else {
            if focusedListIsLoading {
                pendingSelectionOffset = max(0, pendingSelectionOffset + offset)
            }
            return
        }

        let current: Int
        switch focus {
        case .main: current = selectedIndex
        case .browse: current = browseIndex
        case .detail: current = detailStack[detailStack.count - 1].selectedIndex
        }
        let next = clamp(current + offset, count: count)
        guard next != current else { return }
        switch focus {
        case .main: selectedIndex = next
        case .browse: browseIndex = next
        case .detail: detailStack[detailStack.count - 1].selectedIndex = next
        }
    }

    func moveRight() {
        guard canMoveRight else { return }
        switch focus {
        case .main:
            if !detailStack.isEmpty {
                focus = .detail
            } else {
                // Land on the row beside the current song.
                browseIndex = clamp(selectedIndex, count: browseItems.count)
                focus = .browse
            }
        case .browse, .detail:
            activateSelection()
        }
    }

    func moveLeft() {
        switch focus {
        case .main:
            return
        case .browse:
            guard !searchTrackItems.isEmpty else { return }
            selectedIndex = clamp(browseIndex, count: searchTrackItems.count)
            focus = .main
        case .detail:
            popDetail()
        }
    }

    /// Enter: play a song, or open an artist / album.
    func activateSelection() {
        switch focus {
        case .main:
            guard let track = selectedMainItem?.track else { return }
            requestPlay(track.playbackTarget, label: track.name)
        case .browse:
            guard let item = selectedBrowseItem else { return }
            openDetail(item.detailPage)
        case .detail:
            if let track = selectedDetailTrack {
                requestPlay(track.playbackTarget, label: track.name)
            } else if let album = selectedDetailAlbum {
                openDetail(.album(album))
            }
        }
    }

    /// Shift+Enter: play the whole album or artist instead of drilling in.
    func playSelectionContext() {
        switch focus {
        case .main:
            activateSelection()
        case .browse:
            guard let item = selectedBrowseItem else { return }
            playContext(of: item.detailPage)
        case .detail:
            if let album = selectedDetailAlbum {
                playContext(of: .album(album))
            } else if let page = currentDetail?.page {
                playContext(of: page)
            }
        }
    }

    /// Cmd+Enter: queue a song, or every track on an album.
    func queueSelection() {
        switch focus {
        case .main:
            guard let track = selectedMainItem?.track else { return }
            requestQueue([track.uri], label: track.name)
        case .browse:
            switch selectedBrowseItem {
            case .album(let album):
                queueAlbum(album)
            case .artist:
                showTransientMessage("Open the artist and pick an album to queue.")
            case nil:
                return
            }
        case .detail:
            if let track = selectedDetailTrack {
                requestQueue([track.uri], label: track.name)
            } else if let album = selectedDetailAlbum {
                queueAlbum(album)
            }
        }
    }

    /// Cmd+L: like the highlighted song, or what's playing when nothing is highlighted.
    func toggleLikeForSelection() {
        if let track = selectedTrack {
            toggleLike(uri: track.uri, name: track.name)
        } else if case .showing(let summary) = nowPlayingState, let uri = summary.trackURI {
            toggleLike(uri: uri, name: summary.title)
        }
    }

    // MARK: Mouse

    func activateMainItem(at index: Int) {
        guard mainItems.indices.contains(index) else { return }
        selectedIndex = index
        focus = .main
        activateSelection()
    }

    func activateBrowseItem(at index: Int) {
        guard browseItems.indices.contains(index) else { return }
        browseIndex = index
        focus = .browse
        activateSelection()
    }

    func activateDetailItem(at index: Int) {
        guard let entry = currentDetail, index >= 0, index < entry.content.itemCount else { return }
        detailStack[detailStack.count - 1].selectedIndex = index
        focus = .detail
        activateSelection()
    }

    func playCurrentDetail() {
        guard let page = currentDetail?.page else { return }
        playContext(of: page)
    }

    func popDetail() {
        guard let removed = detailStack.popLast() else { return }
        detailTask?.cancel()

        if let parent = detailStack.last {
            focus = .detail
            if parent.content == .loading {
                loadDetail(parent.page)
            }
        } else {
            if let index = browseItems.firstIndex(where: { $0.detailPage == removed.page }) {
                browseIndex = index
            }
            focus = browseItems.isEmpty ? .main : .browse
        }
    }

    // MARK: Likes

    func toggleLike(uri: String, name: String) {
        guard uri.hasPrefix("spotify:track:") else {
            showTransientMessage("Only Spotify tracks can be added to Liked Songs.", isError: true)
            return
        }

        Task {
            if await apiClient.tokenGrants(SpotifyAuthManager.libraryModifyScope) == false {
                libraryAccessDenied = true
                setInlineMessage("Reconnect Spotify to allow liking songs.")
                return
            }

            do {
                let wasLiked: Bool
                if let known = likedTrackURIs[uri] {
                    wasLiked = known
                } else {
                    wasLiked = try await apiClient.libraryContains(uris: [uri]).first ?? false
                }

                if wasLiked {
                    try await apiClient.removeFromLibrary(uris: [uri])
                } else {
                    try await apiClient.saveToLibrary(uris: [uri])
                }
                likedTrackURIs[uri] = !wasLiked
                showTransientMessage(wasLiked ? "Removed \(name) from Liked Songs" : "Added \(name) to Liked Songs")
            } catch SpotifyAPIError.insufficientScope {
                libraryAccessDenied = true
                setInlineMessage("Reconnect Spotify to allow liking songs.")
            } catch {
                setInlineMessage(error.localizedDescription)
            }
        }
    }

    /// Never reuse account-specific reads across sign-outs or reconnects.
    func resetLibraryAccess() {
        cancelNowPlayingRefresh()
        for task in likedChecks.values { task.cancel() }
        likedChecks.removeAll()
        recentTask?.cancel()
        recentReadAt = nil
        recentState = .idle
        libraryAccessDenied = false
        likedTrackURIs.removeAll()
    }

    // MARK: Messages and requests

    func setInlineMessage(_ message: String, isError: Bool = true, isLoading: Bool = false) {
        messageClearTask?.cancel()
        inlineMessage = message
        inlineMessageIsError = isError
        inlineMessageIsLoading = isLoading && !isError
    }

    /// Shows a confirmation that clears itself unless something replaced it.
    func showTransientMessage(_ message: String, isError: Bool = false, duration: Duration = .seconds(2)) {
        setInlineMessage(message, isError: isError)
        messageClearTask = Task {
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled, inlineMessage == message else { return }
            clearMessage()
        }
    }

    func clearMessage() {
        messageClearTask?.cancel()
        inlineMessage = nil
        inlineMessageIsError = false
        inlineMessageIsLoading = false
    }

    func requestLogin() {
        guard !loginInProgress else { return }
        onLoginRequested?()
    }

    func requestOpenSpotify() {
        onOpenSpotifyRequested?()
    }

    func requestSeek(to positionMS: Int) {
        let position = max(0, positionMS)
        lastRequestedSeekMs = position
        // Move the bar immediately, holding it at the target until Spotify has likely seeked.
        if case .showing(let summary) = nowPlayingState {
            let now = Date()
            nowPlayingState = .showing(summary.with(
                progressMs: position,
                sampledAt: now.addingTimeInterval(Self.expectedSeekDelay)
            ))
            trustedPositionAt = now
        }
        Task {
            await onSeekRequested?(position)
        }
    }

    enum TransportAction {
        case playPause
        case next
        case previous
    }

    func requestTransport(_ action: TransportAction) {
        // Flip play state right away; Spotify's own broadcast confirms it a moment later.
        if action == .playPause, case .showing(let summary) = nowPlayingState {
            let now = Date()
            nowPlayingState = .showing(summary.with(
                isPlaying: !summary.isPlaying,
                progressMs: summary.progressMs(at: now),
                sampledAt: now
            ))
        }
        onTransportRequested?(action)
    }

    /// Spotify accepted the seek, so playback restarts from the target about now.
    func seekSucceeded(at positionMS: Int) {
        // A newer seek has already moved the bar.
        guard lastRequestedSeekMs == max(0, positionMS), case .showing(let summary) = nowPlayingState else { return }
        let now = Date()
        nowPlayingState = .showing(summary.with(progressMs: max(0, positionMS), sampledAt: now))
        trustedPositionAt = now
    }

    func setLoginInProgress(_ inProgress: Bool) {
        loginInProgress = inProgress
    }

    func presentSetup(clientID: String, hasSavedClientID: Bool) {
        presentationTask?.cancel()
        cancelNowPlayingRefresh()
        searchTask?.cancel()
        recentTask?.cancel()
        queueTask?.cancel()
        activeMode = .search
        resetSelection()
        recentState = .idle
        queueState = .idle
        nowPlayingState = .hidden
        setupClientID = clientID
        self.hasSavedClientID = hasSavedClientID
        panelState = .setupRequired
        requestSearchFocus()
    }

    func saveClientID() {
        onSaveClientIDRequested?(setupClientID)
    }

    func clearConfiguration() {
        onClearConfigurationRequested?()
    }

    func requestSearchFocus() {
        focusRequestID = UUID()
    }

    func clearQuery() {
        query = ""
    }

    // MARK: Now playing

    /// Only a passive reopen can reuse a read. Commands and track changes always refresh.
    private func refreshPlaybackOnOpen() {
        guard !nowPlayingRefreshInProgress else { return }
        if let playbackReadAt, playbackReadAt.duration(to: .now) < .seconds(3) {
            switch nowPlayingState {
            case .hidden: return
            case .showing(let summary) where summary.remainingMs(at: Date()) != 0:
                if isPresented { checkLikedState(for: summary.trackURI) }
                return
            default: break
            }
        }
        refreshNowPlaying()
    }

    func refreshNowPlaying() {
        cancelNowPlayingRefresh()

        guard canShowNowPlaying else {
            nowPlayingState = .hidden
            return
        }

        if nowPlayingState == .hidden {
            nowPlayingState = .loading
        }

        nowPlayingTask = Task {
            defer {
                if !Task.isCancelled { nowPlayingTask = nil }
            }

            var attempt = 1
            while true {
                do {
                    let playbackState = try await apiClient.currentPlaybackState()
                    guard !Task.isCancelled else { return }
                    let fetched = Self.makeNowPlayingSummary(from: playbackState, sampledAt: Date())

                    let resolved: NowPlayingSummary?
                    switch Self.reconcile(fetched, withLocalEvent: lastPlayerEvent, now: Date()) {
                    case .accept(let summary):
                        playbackReadAt = .now
                        resolved = summary
                    case .stale where attempt < Self.staleRefreshAttempts:
                        // The Web API trails the desktop app by a second or so after a track change.
                        attempt += 1
                        try await Task.sleep(for: Self.staleRefreshDelay)
                        continue
                    case .stale:
                        // Still behind: keep what the local Spotify app reported rather than reverting.
                        if case .showing = nowPlayingState { return }
                        resolved = fetched
                    }

                    guard let fetchedSummary = resolved else {
                        nowPlayingState = .hidden
                        return
                    }
                    let summary = Self.keepingTrustedPosition(
                        fetchedSummary,
                        shown: nowPlayingState,
                        trustedAt: trustedPositionAt,
                        now: Date()
                    )
                    nowPlayingState = .showing(summary)
                    // The heart is only visible in the panel, so don't spend a request on it otherwise.
                    if isPresented {
                        checkLikedState(for: summary.trackURI)
                    }
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                    if nowPlayingState == .loading {
                        nowPlayingState = .hidden
                    }
                    return
                }
            }
        }
    }

    /// Applies a broadcast from the local Spotify app, which is always fresher than the Web API.
    /// The broadcast is shown immediately; a new track is then read from the API only while the
    /// panel is open (for artwork and device), and opening the panel refreshes anyway.
    func applyPlayerEvent(_ event: SpotifyPlayerEvent) {
        let now = Date()
        lastPlayerEvent = LocalPlayerEvent(event: event, receivedAt: now)
        guard canShowNowPlaying else { return }

        if event.state == .stopped {
            recentReadAt = nil
            cancelNowPlayingRefresh()
            nowPlayingState = .hidden
            return
        }

        if isShowingTrack(event.trackURI) {
            showLocalPlayback(event, at: now)
            return
        }

        recentReadAt = nil
        guard event.title != nil else {
            playbackReadAt = nil
            if isPresented { refreshNowPlaying() }
            return
        }

        // Drop any in-flight read: it was issued before this track started and would revert it.
        cancelNowPlayingRefresh()
        showLocalPlayback(event, at: now)
        if isPresented {
            refreshNowPlaying()
        }
    }

    private func isShowingTrack(_ uri: String?) -> Bool {
        guard let uri, case .showing(let summary) = nowPlayingState else { return false }
        return summary.trackURI == uri
    }

    /// Shows what the desktop app reported: updates play state and position in place for the
    /// current track, or replaces the summary (without artwork or device) for a new one.
    private func showLocalPlayback(_ event: SpotifyPlayerEvent, at now: Date) {
        if event.positionMs != nil {
            trustedPositionAt = now
        }
        if case .showing(let summary) = nowPlayingState, isShowingTrack(event.trackURI) {
            nowPlayingState = .showing(summary.with(
                isPlaying: event.state == .playing,
                progressMs: event.positionMs ?? summary.progressMs(at: now),
                sampledAt: now
            ))
        } else if let title = event.title {
            nowPlayingState = .showing(NowPlayingSummary(
                trackURI: event.trackURI,
                title: title,
                artistLine: event.artist ?? "",
                artworkURL: nil,
                isPlaying: event.state == .playing,
                deviceName: nil,
                progressMs: event.positionMs,
                durationMs: event.durationMs,
                sampledAt: now
            ))
        }
    }

    enum NowPlayingReconciliation: Equatable {
        case accept(NowPlayingSummary?)
        /// The API hasn't caught up with what the local Spotify app just broadcast.
        case stale
    }

    /// Checks a Web API read against a recent local broadcast. A different track means the API
    /// is behind; the same track with a different play state keeps the broadcast's state.
    nonisolated static func reconcile(
        _ fetched: NowPlayingSummary?,
        withLocalEvent local: LocalPlayerEvent?,
        now: Date
    ) -> NowPlayingReconciliation {
        guard let local,
              now.timeIntervalSince(local.receivedAt) < localEventTrustWindow,
              local.event.state != .stopped,
              let localURI = local.event.trackURI
        else { return .accept(fetched) }

        guard let fetched, fetched.trackURI == localURI else { return .stale }

        let localIsPlaying = local.event.state == .playing
        guard fetched.isPlaying != localIsPlaying else { return .accept(fetched) }

        let elapsedMs = localIsPlaying ? max(0, Int(now.timeIntervalSince(local.receivedAt) * 1_000)) : 0
        let position = local.event.positionMs.map { $0 + elapsedMs } ?? fetched.progressMs(at: now)
        return .accept(fetched.with(isPlaying: localIsPlaying, progressMs: position, sampledAt: now))
    }

    /// Keeps the shown position over a Web API read of the same track when the shown one came
    /// from a seek or a desktop broadcast moments ago; everything else comes from the read.
    nonisolated static func keepingTrustedPosition(
        _ fetched: NowPlayingSummary,
        shown: NowPlayingState,
        trustedAt: Date?,
        now: Date
    ) -> NowPlayingSummary {
        guard let trustedAt,
              now.timeIntervalSince(trustedAt) < positionTrustWindow,
              case .showing(let current) = shown,
              current.trackURI != nil,
              current.trackURI == fetched.trackURI,
              let position = current.progressMs(at: now)
        else { return fetched }
        return fetched.with(progressMs: position, sampledAt: now)
    }

    func refreshQueueAfterPlaybackChange() {
        if isPresented && activeMode == .queue {
            fetchQueue(force: true)
        } else {
            queueTask?.cancel()
            if queueState != .idle { queueState = .idle }
        }
    }

    func clearNowPlaying() {
        cancelNowPlayingRefresh()
        nowPlayingState = .hidden
    }

    private func cancelNowPlayingRefresh() {
        nowPlayingTask?.cancel()
        nowPlayingTask = nil
        playbackReadAt = nil
    }

    // MARK: Search results

    func applySearchResults(_ results: SearchResults) {
        detailTask?.cancel()
        detailStack = []

        guard !results.isEmpty else {
            pendingSelectionOffset = 0
            selectedIndex = 0
            browseIndex = 0
            focus = .main
            panelState = .empty
            return
        }

        panelState = .results(results)
        // Pending arrow presses made while loading belong to the first nonempty column.
        if results.trackItems.isEmpty {
            focus = .browse
            selectedIndex = 0
            browseIndex = consumePendingSelectionIndex(itemCount: results.browseItems.count)
        } else {
            focus = .main
            selectedIndex = consumePendingSelectionIndex(itemCount: results.trackItems.count)
            browseIndex = 0
        }
    }
}

// MARK: - Private

extension SearchViewModel {
    private var mainItems: [TrackListItem] {
        switch activeMode {
        case .search:
            return searchTrackItems
        case .recent:
            if case .loaded(let items) = recentState { return items }
            return []
        case .queue:
            if case .loaded(let items) = queueState { return items }
            return []
        }
    }

    private var selectionCount: Int {
        switch focus {
        case .main: return mainItems.count
        case .browse: return browseItems.count
        case .detail: return currentDetail?.content.itemCount ?? 0
        }
    }

    private var selectedMainItem: TrackListItem? {
        mainItems.indices.contains(selectedIndex) ? mainItems[selectedIndex] : nil
    }

    private var selectedBrowseItem: BrowseItem? {
        browseItems.indices.contains(browseIndex) ? browseItems[browseIndex] : nil
    }

    private var selectedDetailTrack: SpotifyTrack? {
        guard let entry = currentDetail, case .tracks(let items) = entry.content,
              items.indices.contains(entry.selectedIndex) else { return nil }
        return items[entry.selectedIndex].track
    }

    private var selectedDetailAlbum: SpotifyAlbumItem? {
        guard let entry = currentDetail, case .albums(let albums) = entry.content,
              albums.indices.contains(entry.selectedIndex) else { return nil }
        return albums[entry.selectedIndex]
    }

    /// The song under the keyboard selection, if the focused row is a song.
    private var selectedTrack: SpotifyTrack? {
        switch focus {
        case .main: return selectedMainItem?.track
        case .browse: return nil
        case .detail: return selectedDetailTrack
        }
    }

    private var focusedListIsLoading: Bool {
        switch focus {
        case .detail:
            return currentDetail?.content == .loading
        case .browse:
            return false
        case .main:
            switch activeMode {
            case .search:
                return panelState == .loading
            case .recent:
                return recentState == .loading
            case .queue:
                return queueState == .loading
            }
        }
    }

    private var canShowNowPlaying: Bool {
        switch panelState {
        case .setupRequired, .authenticationRequired:
            return false
        default:
            return true
        }
    }

    private func clamp(_ index: Int, count: Int) -> Int {
        max(0, min(count - 1, index))
    }

    private func consumePendingSelectionIndex(itemCount: Int) -> Int {
        defer { pendingSelectionOffset = 0 }
        guard itemCount > 0 else { return 0 }
        return min(itemCount - 1, pendingSelectionOffset)
    }

    private func resetSelection() {
        detailTask?.cancel()
        detailStack = []
        focus = .main
        selectedIndex = 0
        browseIndex = 0
        pendingSelectionOffset = 0
    }

    private func showAuthenticationRequired(_ message: String) {
        resetLibraryAccess()
        resetSelection()
        nowPlayingState = .hidden
        panelState = .authenticationRequired(message)
    }

    private func requestPlay(_ target: PlaybackTarget, label: String) {
        Task { await onPlayRequested?(target, label) }
    }

    private func requestQueue(_ uris: [String], label: String) {
        Task { await onQueueRequested?(uris, label) }
    }

    private func playContext(of page: DetailPage) {
        requestPlay(.context(uri: page.contextURI, offsetURI: nil), label: page.title)
    }

    private func queueAlbum(_ album: SpotifyAlbumItem) {
        setInlineMessage("Queueing \(album.name)…", isError: false, isLoading: true)
        Task {
            do {
                let tracks = try await apiClient.albumTracks(albumID: album.id)
                guard !tracks.isEmpty else {
                    showTransientMessage("\(album.name) has no playable tracks.", isError: true)
                    return
                }
                await onQueueRequested?(tracks.map(\.uri), album.name)
            } catch {
                setInlineMessage(error.localizedDescription)
            }
        }
    }

    private func openDetail(_ page: DetailPage) {
        guard currentDetail?.page != page else {
            focus = .detail
            return
        }
        pendingSelectionOffset = 0
        detailStack.append(DetailEntry(page: page))
        focus = .detail
        loadDetail(page)
    }

    private func loadDetail(_ page: DetailPage) {
        detailTask?.cancel()
        detailTask = Task {
            let content: DetailContent
            do {
                switch page {
                case .album(let album):
                    let albumReference = album.albumReference
                    let items = try await apiClient.albumTracks(albumID: album.id).map {
                        TrackListItem(track: $0.track(in: albumReference))
                    }
                    content = items.isEmpty ? .empty : .tracks(items)
                case .artist(let artist):
                    let albums = try await apiClient.artistAlbums(artistID: artist.id)
                    content = albums.isEmpty ? .empty : .albums(albums)
                }
            } catch {
                guard !Task.isCancelled else { return }
                content = .error(Self.libraryErrorMessage(error, fallback: "Couldn’t load \(page.title)."))
            }

            guard !Task.isCancelled,
                  let index = detailStack.lastIndex(where: { $0.page == page }) else { return }
            detailStack[index].content = content
            detailStack[index].selectedIndex = consumePendingSelectionIndex(itemCount: content.itemCount)
        }
    }

    static func normalizedQuery(_ query: String) -> String {
        query
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private func startDebouncedSearch(for query: String) {
        debounceTask?.cancel()
        searchTask?.cancel()

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        resetSelection()
        guard !trimmedQuery.isEmpty else {
            if activeMode == .search {
                panelState = isSpotifyConfigured?() == false ? .setupRequired : .helper
            }
            return
        }

        // Retyped or backspaced queries render instantly without another request.
        if let cached = searchCache.value(for: Self.normalizedQuery(trimmedQuery)) {
            applySearchResults(cached)
            return
        }

        if isSpotifyConfigured?() != false {
            panelState = .loading
        }

        debounceTask = Task {
            do {
                try await Task.sleep(for: debounceDelay)
            } catch {
                return
            }
            performSearch(for: trimmedQuery)
        }
    }

    private func performSearch(for query: String) {
        searchTask?.cancel()
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            if activeMode == .search {
                resetSelection()
                panelState = isSpotifyConfigured?() == false ? .setupRequired : .helper
            }
            return
        }

        searchTask = Task {
            guard self.isSpotifyConfigured?() != false else {
                self.presentSetup(clientID: self.currentConfiguredClientID?() ?? "", hasSavedClientID: self.hasSavedClientID)
                return
            }

            let authorizationState = await apiClient.authorizationStateForSearch()
            guard !Task.isCancelled else { return }

            switch authorizationState {
            case .requiresInteractiveLogin:
                showAuthenticationRequired("Sign in to Spotify to search.")
                return
            case .interactiveLoginInProgress:
                showAuthenticationRequired("Finish Spotify login in the browser.")
                return
            case .ready:
                break
            }

            let cacheKey = Self.normalizedQuery(trimmedQuery)
            if let cached = searchCache.value(for: cacheKey) {
                applySearchResults(cached)
                return
            }
            panelState = .loading

            do {
                let results = try await apiClient.search(query: trimmedQuery)
                guard !Task.isCancelled else { return }
                searchCache.insert(results, for: cacheKey)
                applySearchResults(results)
            } catch {
                guard !Task.isCancelled else { return }
                panelState = .error(error.localizedDescription)
            }
        }
    }

    private func fetchRecentTracks() {
        guard isSpotifyConfigured?() != false else {
            presentSetup(clientID: currentConfiguredClientID?() ?? "", hasSavedClientID: hasSavedClientID)
            return
        }
        if recentState == .loading { return }
        if recentState.shouldSkipFetch, let recentReadAt, recentReadAt.duration(to: .now) < .seconds(15) { return }

        recentTask?.cancel()
        recentState = .loading
        selectedIndex = 0
        pendingSelectionOffset = 0
        recentTask = Task {
            do {
                let items = try await apiClient.recentlyPlayedTracks()
                guard !Task.isCancelled else { return }
                let rows = items.map { item in
                    TrackListItem(
                        id: "recent-\(item.playedAt?.timeIntervalSince1970 ?? 0)-\(item.track.id)",
                        track: item.track,
                        metadata: Self.relativePlayedTime(from: item.playedAt)
                    )
                }
                recentReadAt = .now
                recentState = rows.isEmpty ? .empty : .loaded(rows)
                if activeMode == .recent {
                    selectedIndex = consumePendingSelectionIndex(itemCount: rows.count)
                }
            } catch {
                guard !Task.isCancelled else { return }
                recentState = .error(Self.libraryErrorMessage(error, fallback: "Couldn't load recent tracks."))
            }
        }
    }

    private func fetchQueue(force: Bool) {
        guard isSpotifyConfigured?() != false else {
            presentSetup(clientID: currentConfiguredClientID?() ?? "", hasSavedClientID: hasSavedClientID)
            return
        }
        if !force, queueState.shouldSkipFetch { return }

        queueTask?.cancel()
        queueState = .loading
        selectedIndex = 0
        pendingSelectionOffset = 0
        queueTask = Task {
            do {
                let response = try await apiClient.currentQueue()
                guard !Task.isCancelled else { return }
                var rows: [TrackListItem] = []
                if let currentlyPlaying = response.currentlyPlaying {
                    rows.append(
                        TrackListItem(
                            id: "queue-current-\(currentlyPlaying.id)",
                            track: currentlyPlaying,
                            metadata: "Now playing"
                        )
                    )
                }
                let upcomingTracks = Self.deduplicatedQueueTracks(
                    response.queue,
                    excludingCurrentTrackID: response.currentlyPlaying?.id
                )
                rows.append(
                    contentsOf: upcomingTracks.enumerated().map { index, track in
                        TrackListItem(
                            id: "queue-\(index)-\(track.id)",
                            track: track,
                            metadata: "#\(index + 1) in queue"
                        )
                    }
                )
                queueState = rows.isEmpty ? .empty : .loaded(rows)
                if activeMode == .queue {
                    selectedIndex = consumePendingSelectionIndex(itemCount: rows.count)
                }
            } catch {
                guard !Task.isCancelled else { return }
                queueState = .error(Self.libraryErrorMessage(error, fallback: "Couldn't load the queue."))
            }
        }
    }

    private func nowPlayingStateDidChange(from oldValue: NowPlayingState) {
        guard oldValue != nowPlayingState else { return }
        switch nowPlayingState {
        case .showing(let summary):
            if case .showing(let previous) = oldValue, previous.trackURI != summary.trackURI {
                recentReadAt = nil
            }
            onNowPlayingChanged?(summary)
            scheduleTrackEndRefresh(for: summary)
        case .hidden:
            onNowPlayingChanged?(nil)
            trackEndRefreshTask?.cancel()
        case .loading:
            break
        }
    }

    /// Re-reads playback just after the current track should end, so the dock and menu bar
    /// roll over to the next song without polling. Local Spotify broadcasts usually arrive
    /// first and reschedule this, so it only costs a request for playback on other devices.
    private func scheduleTrackEndRefresh(for summary: NowPlayingSummary) {
        trackEndRefreshTask?.cancel()
        guard summary.isPlaying,
              let remainingMs = summary.remainingMs(at: Date()),
              remainingMs < 60 * 60 * 1_000 else { return }

        trackEndRefreshTask = Task {
            do {
                // The floor stops a track that reports no time left from re-reading in a tight loop.
                try await Task.sleep(for: .milliseconds(max(remainingMs + 1_500, 5_000)))
            } catch {
                return
            }
            refreshNowPlaying()
        }
    }

    private func checkLikedState(for uri: String?) {
        guard let uri, uri.hasPrefix("spotify:track:"), likedTrackURIs[uri] == nil,
              likedChecks[uri] == nil, !libraryAccessDenied else { return }
        likedChecks[uri] = Task {
            defer { if !Task.isCancelled { likedChecks[uri] = nil } }
            let granted = await apiClient.tokenGrants(SpotifyAuthManager.libraryModifyScope)
            guard !Task.isCancelled else { return }
            guard granted != false else {
                libraryAccessDenied = true
                return
            }
            do {
                if let liked = try await apiClient.libraryContains(uris: [uri]).first,
                   !Task.isCancelled, likedTrackURIs[uri] == nil {
                    likedTrackURIs[uri] = liked
                }
            } catch SpotifyAPIError.insufficientScope {
                guard !Task.isCancelled else { return }
                libraryAccessDenied = true
            } catch {
                AppLogger.shared.log("liked-state check failed error=\(error.localizedDescription)", category: "library")
            }
        }
    }

    private static func makeNowPlayingSummary(from playbackState: SpotifyPlaybackState?, sampledAt: Date) -> NowPlayingSummary? {
        guard let playbackState, let item = playbackState.item else {
            return nil
        }

        return NowPlayingSummary(
            trackURI: item.uri,
            title: item.name,
            artistLine: item.artistLine,
            artworkURL: item.artworkURL,
            isPlaying: playbackState.isPlaying,
            deviceName: playbackState.device?.name,
            progressMs: playbackState.progressMs,
            durationMs: item.durationMs,
            sampledAt: sampledAt
        )
    }

    private static let playedTimeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    private static func relativePlayedTime(from date: Date?) -> String? {
        guard let date else { return nil }
        return "Played \(playedTimeFormatter.localizedString(for: date, relativeTo: Date()))"
    }

    private static func libraryErrorMessage(_ error: Error, fallback: String) -> String {
        if let apiError = error as? SpotifyAPIError {
            switch apiError {
            case .unauthorized:
                return "Reconnect Spotify to enable this view."
            default:
                return apiError.localizedDescription
            }
        }
        return error.localizedDescription.isEmpty ? fallback : error.localizedDescription
    }

    nonisolated static func deduplicatedQueueTracks(
        _ tracks: [SpotifyTrack],
        excludingCurrentTrackID currentTrackID: String?
    ) -> [SpotifyTrack] {
        var seenTrackIDs = Set<String>()
        if let currentTrackID {
            seenTrackIDs.insert(currentTrackID)
        }

        return tracks.filter { track in
            guard !seenTrackIDs.contains(track.id) else { return false }
            seenTrackIDs.insert(track.id)
            return true
        }
    }
}

#if DEBUG
extension SearchViewModel {
    func cacheSearchResultsForTesting(_ results: SearchResults, query: String) {
        searchCache.insert(results, for: Self.normalizedQuery(query))
    }

    func showNowPlayingForTesting(_ summary: NowPlayingSummary) {
        nowPlayingState = .showing(summary)
    }

    func waitForReadsForTesting() async {
        await presentationTask?.value
        await nowPlayingTask?.value
        await recentTask?.value
        await queueTask?.value
    }
}
#endif

private extension TrackCollectionState {
    var shouldSkipFetch: Bool {
        switch self {
        case .loading, .loaded, .empty:
            return true
        case .idle, .error:
            return false
        }
    }
}
