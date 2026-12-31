import Foundation

@MainActor
final class LyricsViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case loading
        case loaded(Lyrics)
        case unavailable
        case failed
    }

    @Published private(set) var state: State = .idle
    /// Whether the lyrics card is open beside the panel. Remembered across launches.
    @Published private(set) var isEnabled: Bool

    private let client: LyricsClient
    private let defaults: UserDefaults
    private static let enabledKey = "lyrics.enabled"
    private var loadedRequestID: String?
    private var loadGeneration = 0

    init(client: LyricsClient, defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func toggleEnabled() {
        isEnabled.toggle()
        defaults.set(isEnabled, forKey: Self.enabledKey)
    }

    /// Loads lyrics for the playing track. Called from the card's `.task(id:)`, which
    /// cancels the previous lookup when the track changes.
    func load(_ request: LyricsRequest) async {
        if request.id == loadedRequestID {
            switch state {
            case .loaded, .unavailable:
                return
            case .idle, .failed, .loading:
                break
            }
        }

        // A quick reopen can replace a cancelled lookup for the same song
        // before the old URLSession task has delivered its cancellation.
        loadGeneration += 1
        let generation = loadGeneration
        loadedRequestID = request.id
        state = .loading

        let result: Result<Lyrics?, Error>
        do {
            result = .success(try await client.lyrics(for: request))
        } catch {
            result = .failure(error)
        }

        guard generation == loadGeneration else { return }
        // A cancelled lookup (card closed mid-request) should retry next time, not show an error.
        guard !Task.isCancelled else {
            loadedRequestID = nil
            state = .idle
            return
        }

        switch result {
        case .success(let lyrics):
            state = lyrics.map(State.loaded) ?? .unavailable
        case .failure(let error):
            AppLogger.shared.log("lyrics lookup failed: \(error.localizedDescription)", category: "lyrics")
            state = .failed
        }
    }

    func retry(_ request: LyricsRequest) async {
        loadedRequestID = nil
        await load(request)
    }
}
