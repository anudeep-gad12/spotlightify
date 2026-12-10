import AppKit
import SwiftUI

enum SearchPanelLayout {
    /// The visible card: one map, land on the left and water on the right.
    static let cardWidth: CGFloat = 1080
    static let cardHeight: CGFloat = 680
    static let cornerRadius: CGFloat = 30
    /// Transparent margin around the card, room for its drawn shadow.
    static let windowInset: CGFloat = 32
    static let windowWidth = cardWidth + windowInset * 2
    static let windowHeight = cardHeight + windowInset * 2
    /// Width of the artists / albums / detail column beside the songs.
    static let browseColumnWidth: CGFloat = 272

    /// Where the coast sits while listening (land swells) and while working (water floods in).
    static let listeningCoast = Coast(split: 0.56, swell: 56)
    static let workingCoast = Coast(split: 0.30, swell: 40)

    static let landPadding: CGFloat = 34
    static let waterTrailingPadding: CGFloat = 30
    /// Clearance between content and the coastline on either side.
    static let shoreClearance: CGFloat = 22

    struct Coast: Equatable {
        let split: CGFloat
        let swell: CGFloat

        /// The deepest bay, so land content never touches the water.
        var landContentWidth: CGFloat {
            CoastlineShape.innermostX(split: split, swell: swell, width: cardWidth) - landPadding - shoreClearance
        }

        /// The furthest headland, so water content never runs aground.
        var waterLeading: CGFloat {
            CoastlineShape.outermostX(split: split, swell: swell, width: cardWidth) + shoreClearance
        }

        var waterContentWidth: CGFloat {
            cardWidth - waterLeading - waterTrailingPadding
        }
    }
}

enum PlaybackTime {
    static func format(_ milliseconds: Int?) -> String {
        guard let milliseconds else { return "--:--" }
        let totalSeconds = max(0, milliseconds / 1_000)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}

/// Motion for the map: everything that moves takes about 0.4s and overshoots a touch before settling.
enum MapMotion {
    static let coast = Animation.spring(response: 0.42, dampingFraction: 0.74)
    static let quick = Animation.spring(response: 0.28, dampingFraction: 0.78)
    static let tint = Animation.easeInOut(duration: 0.6)

    /// Reduce Motion snaps the coast instead of sliding it.
    static func coast(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : coast
    }

    static func quick(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : quick
    }
}

struct WindowDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DraggableView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DraggableView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}

extension AppearancePreference {
    var symbolName: String {
        switch self {
        case .system:
            return "circle.lefthalf.filled"
        case .light:
            return "sun.max.fill"
        case .dark:
            return "moon.fill"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

extension NSColor {
    fileprivate convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    fileprivate static func map(light: UInt32, dark: UInt32, alpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(hex: dark, alpha: alpha)
                : NSColor(hex: light, alpha: alpha)
        }
    }
}

/// Styles the text editor behind the panel's fields: sun-yellow selection and an ink caret,
/// instead of AppKit's accent blue and inactive grey. SwiftUI brings its own field editor,
/// so the panel window applies this whenever one becomes first responder.
enum MapFieldEditor {
    @MainActor
    static func style(_ editor: NSTextView) {
        editor.selectedTextAttributes = [
            .backgroundColor: NSColor(hex: 0xF5E211),
            .foregroundColor: NSColor(hex: 0x2C2E2A)
        ]
        editor.insertionPointColor = .map(light: 0x2C2E2A, dark: 0xF1EDE0)
    }

    @MainActor
    static func styleFirstResponder(of window: NSWindow) {
        if let editor = window.firstResponder as? NSTextView, editor.isFieldEditor {
            style(editor)
        }
    }
}

/// The guide-map palette. Flat colour only: land, water, ink, and four control colours.
extension Color {
    // Water: the ground everything on the right side sits on.
    static let water = Color(nsColor: .map(light: 0xF5F1E4, dark: 0x1D1F1B))
    static let ink = Color(nsColor: .map(light: 0x2C2E2A, dark: 0xF1EDE0))
    static let inkSecondary = Color(nsColor: .map(light: 0x3C3E39, dark: 0xDCD8CB))
    static let inkMuted = Color(nsColor: .map(light: 0x595B54, dark: 0xB2AFA3))
    static let inkFaint = Color(nsColor: .map(light: 0x6A6C65, dark: 0x9A978C))
    static let overlayInk = Color(nsColor: .map(light: 0x2C2E2A, dark: 0xF1EDE0))
    static let separator = Color(nsColor: .map(light: 0x2C2E2A, dark: 0xF1EDE0, alpha: 0.16))
    static let panelShadow = Color.black

    // Land: default colour before the album art tints it, and the ink that sits on any land.
    static let landGreen = Color(nsColor: NSColor(hex: 0x8ED462))
    /// Text on the land: dark ink on the bright day land, cream on the deep night land.
    static let landInk = Color(nsColor: .map(light: 0x2C2E2A, dark: 0xF1EDE0))
    /// Text and chips on the colour capsules and the yellow selection, in either theme.
    static let capsuleInk = Color(nsColor: NSColor(hex: 0x2C2E2A))
    static let landWater = Color(nsColor: NSColor(hex: 0xF5F1E4))

    // Controls are capsules in these four, always with land ink on them.
    static let sun = Color(nsColor: NSColor(hex: 0xF5E211))
    static let coral = Color(nsColor: NSColor(hex: 0xFF705D))
    static let pond = Color(nsColor: NSColor(hex: 0x2BA0FF))
    static let lilac = Color(nsColor: NSColor(hex: 0xEBC1FF))
}
