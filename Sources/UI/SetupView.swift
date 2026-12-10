import SwiftUI

/// First-launch form for pasting the user's own Spotify Client ID.
struct SetupView<ClientIDField: View>: View {
    @ObservedObject var viewModel: SearchViewModel
    /// Supplied by the parent so it can own focus for the text field.
    @ViewBuilder let clientIDField: () -> ClientIDField

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bring your own Spotify app")
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Color.ink)

                    Text("Create a Spotify developer app, add the redirect below, then paste its Client ID here. It stays on this Mac.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 14) {
                    SetupStep(number: "1", title: "Add this redirect URI", detail: viewModel.redirectURI, isCode: true)
                    SetupStep(number: "2", title: "Enable the Web API", detail: "Tick Spotify Web API in the app’s settings.")
                    SetupStep(number: "3", title: "Paste the Client ID", detail: "Not the client secret. Spotlightify never uses it.")
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Client ID")
                        .font(.system(size: 12, weight: .bold))
                        .textCase(.uppercase)
                        .tracking(0.8)
                        .foregroundStyle(Color.ink)

                    clientIDField()
                        .padding(.horizontal, 18)
                        .frame(height: 44)
                        .overlay(Capsule(style: .circular).strokeBorder(Color.ink, lineWidth: 1.5))
                }

                HStack(spacing: 10) {
                    MapCapsule(title: "Save Client ID", symbol: "checkmark", fill: .sun, help: "Save the Client ID") {
                        viewModel.saveClientID()
                    }

                    if viewModel.hasSavedClientID {
                        Button("Clear saved setup") {
                            viewModel.clearConfiguration()
                        }
                        .buttonStyle(OutlineCapsuleStyle())
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
    }
}

private struct SetupStep: View {
    let number: String
    let title: String
    let detail: String
    var isCode = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.capsuleInk)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.pond))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.ink)

                Text(detail)
                    .font(.system(size: 13, weight: isCode ? .semibold : .medium, design: isCode ? .monospaced : .default))
                    .foregroundStyle(isCode ? Color.ink : Color.inkMuted)
                    .textSelection(.enabled)
            }
        }
    }
}

struct AuthenticationPrompt: View {
    @ObservedObject var viewModel: SearchViewModel
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connect Spotify")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(Color.ink)
                Text(message)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            MapCapsule(
                title: viewModel.loginInProgress ? "Waiting for Spotify…" : "Sign in with Spotify",
                symbol: "arrow.right",
                fill: .sun,
                help: "Opens Spotify sign-in in your browser"
            ) {
                viewModel.requestLogin()
            }
            .disabled(viewModel.loginInProgress)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
