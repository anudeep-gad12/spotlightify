import AppKit
import SwiftUI

// MARK: - Coastline

/// The land: everything left of a smooth coast of headlands and bays.
/// Animating `split` and `swell` redraws the whole coast, which is the panel's signature move.
struct CoastlineShape: Shape {
    var split: CGFloat
    var swell: CGFloat

    init(_ coast: SearchPanelLayout.Coast) {
        split = coast.split
        swell = coast.swell
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(split, swell) }
        set {
            split = newValue.first
            swell = newValue.second
        }
    }

    /// Coast points as (fraction of height, offset in units of swell), top to bottom.
    private static let profile: [(y: CGFloat, x: CGFloat)] = [
        (-0.02, 0.45),
        (0.17, 1.0),
        (0.45, -0.35),
        (0.73, 0.8),
        (1.02, 0.05)
    ]

    /// Catmull-Rom overshoots its points slightly, so the extremes carry a small margin.
    static func innermostX(split: CGFloat, swell: CGFloat, width: CGFloat) -> CGFloat {
        width * split - swell * 0.45
    }

    static func outermostX(split: CGFloat, swell: CGFloat, width: CGFloat) -> CGFloat {
        width * split + swell * 1.08
    }

    func path(in rect: CGRect) -> Path {
        let baseX = rect.minX + rect.width * split
        let points = Self.profile.map {
            CGPoint(x: baseX + swell * $0.x, y: rect.minY + rect.height * $0.y)
        }

        var path = Path()
        path.move(to: CGPoint(x: rect.minX - 1, y: points[0].y))
        path.addLine(to: points[0])
        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, points.count - 1)]
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            )
        }
        path.addLine(to: CGPoint(x: rect.minX - 1, y: points[points.count - 1].y))
        path.closeSubpath()
        return path
    }
}

// MARK: - Lobe

/// A soft, slightly irregular squircle: album art is cropped to it, like a photo on a guide map.
struct LobeShape: Shape {
    /// Per-point radius factors around the shape; uneven on purpose.
    private static let factors: [CGFloat] = [1.0, 0.97, 0.99, 0.95, 1.0, 0.98, 0.97, 1.0, 0.96, 0.99, 1.0, 0.97]

    func path(in rect: CGRect) -> Path {
        let count = Self.factors.count
        let exponent: CGFloat = 2 / 3.4
        let points: [CGPoint] = (0..<count).map { index in
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi
            let cosine = cos(angle)
            let sine = sin(angle)
            let x = copysign(pow(abs(cosine), exponent), cosine)
            let y = copysign(pow(abs(sine), exponent), sine)
            let factor = Self.factors[index]
            return CGPoint(
                x: rect.midX + x * rect.width / 2 * factor,
                y: rect.midY + y * rect.height / 2 * factor
            )
        }

        var path = Path()
        path.move(to: points[0])
        for index in 0..<count {
            let p0 = points[(index - 1 + count) % count]
            let p1 = points[index]
            let p2 = points[(index + 1) % count]
            let p3 = points[(index + 2) % count]
            path.addCurve(
                to: p2,
                control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            )
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Capsule controls

/// A colour capsule with a round ink chip. The chip rides the trailing edge and crosses to the
/// leading edge while the control is live (playing, liked, lyrics on).
struct MapCapsule: View {
    var title: String?
    let symbol: String
    let fill: Color
    var isLive = false
    var help: String = ""
    let action: () -> Void

    @Namespace private var namespace
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    private var leadingPadding: CGFloat { title == nil || isLive ? 4 : 14 }
    private var trailingPadding: CGFloat { title == nil || !isLive ? 4 : 14 }

    private var content: some View {
        HStack(spacing: 8) {
            if isLive { chip }
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.capsuleInk)
                    .lineLimit(1)
                    .fixedSize()
            }
            if !isLive { chip }
        }
    }

    private var hoverRing: some View {
        Capsule(style: .circular)
            .strokeBorder(Color.capsuleInk.opacity(isHovered ? 0.35 : 0), lineWidth: 1.5)
    }

    var body: some View {
        Button(action: action) {
            content
                .padding(.leading, leadingPadding)
                .padding(.trailing, trailingPadding)
                // Chip-only capsules stay wide enough to show which edge the chip sits on.
                .frame(minWidth: title == nil ? 54 : nil, alignment: isLive ? .leading : .trailing)
                .frame(height: 34)
                .background(Capsule(style: .circular).fill(fill))
                .overlay(hoverRing)
                .contentShape(Capsule(style: .circular))
                .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(PressScaleStyle())
        .animation(MapMotion.quick(reduceMotion: reduceMotion), value: isLive)
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(title ?? help)
        .accessibilityAddTraits(isLive ? .isSelected : [])
    }

    private var chip: some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color.landWater)
            .frame(width: 26, height: 26)
            .background(Circle().fill(Color.capsuleInk))
            .matchedGeometryEffect(id: "chip", in: namespace)
    }
}

/// A plain ink chip, for secondary transport controls next to the capsules.
struct MapChipButton: View {
    let symbol: String
    let help: String
    var size: CGFloat = 34
    var foreground: Color = .landInk
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background(Circle().fill(foreground.opacity(isHovered ? 0.16 : 0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { isHovered = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// The secondary control: an ink outline capsule on the water.
struct OutlineCapsuleStyle: ButtonStyle {
    var isActive = false
    var showsOutline = true

    func makeBody(configuration: Configuration) -> some View {
        OutlineCapsuleBody(configuration: configuration, isActive: isActive, showsOutline: showsOutline)
    }

    private struct OutlineCapsuleBody: View {
        let configuration: Configuration
        let isActive: Bool
        let showsOutline: Bool
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isActive ? Color.capsuleInk : Color.ink)
                .padding(.horizontal, 13)
                .frame(height: 30)
                .background(Capsule(style: .circular).fill(isActive ? Color.pond : Color.ink.opacity(isHovered ? 0.07 : 0)))
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(isActive || !showsOutline ? Color.clear : Color.ink.opacity(0.55), lineWidth: 1.2)
                )
                .contentShape(Capsule(style: .circular))
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .onHover { isHovered = $0 }
        }
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Rows

/// Hover and selection for result rows: the selected row is a sun-yellow capsule.
struct MapRowHighlight: ViewModifier {
    let isSelected: Bool

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(
                Capsule(style: .circular)
                    .fill(isSelected ? Color.sun : Color.ink.opacity(isHovered ? 0.06 : 0))
            )
            .contentShape(Capsule(style: .circular))
            .onHover { isHovered = $0 }
    }
}

extension View {
    /// Row text: land ink on the yellow selection (in either theme), water ink otherwise.
    func rowForeground(_ isSelected: Bool, muted: Bool = false) -> some View {
        foregroundStyle(isSelected ? Color.capsuleInk.opacity(muted ? 0.78 : 1) : (muted ? Color.inkMuted : Color.ink))
    }
}

// MARK: - Land colour

/// Picks a flat land colour from album art: the most common vivid hue, lifted until land ink
/// reads on it at AA contrast. Returns nil for art with no real colour (greys, black and white).
enum ArtworkTint {
    /// Relative luminance the land must reach so #2C2E2A ink clears 4.5:1 with margin.
    static let minimumLuminance: CGFloat = 0.36

    static func landColor(for image: NSImage) -> NSColor? {
        let side = 24
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(
                data: nil,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data else { return nil }
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)

        let binCount = 18
        var weights = [CGFloat](repeating: 0, count: binCount)
        var sums = [(r: CGFloat, g: CGFloat, b: CGFloat)](repeating: (0, 0, 0), count: binCount)
        var totalWeight: CGFloat = 0

        for index in 0..<(side * side) {
            let r = CGFloat(pixels[index * 4]) / 255
            let g = CGFloat(pixels[index * 4 + 1]) / 255
            let b = CGFloat(pixels[index * 4 + 2]) / 255
            let color = NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
            color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
            guard brightness > 0.18, saturation > 0.18 else { continue }
            let weight = saturation * brightness
            let bin = min(binCount - 1, Int(hue * CGFloat(binCount)))
            weights[bin] += weight
            sums[bin].r += r * weight
            sums[bin].g += g * weight
            sums[bin].b += b * weight
            totalWeight += weight
        }

        // Fewer than ~6% of pixels carrying colour means the art is effectively neutral.
        guard totalWeight > CGFloat(side * side) * 0.06,
              let best = weights.indices.max(by: { weights[$0] < weights[$1] }),
              weights[best] > 0
        else { return nil }

        let average = NSColor(
            srgbRed: sums[best].r / weights[best],
            green: sums[best].g / weights[best],
            blue: sums[best].b / weights[best],
            alpha: 1
        )
        return flattened(average)
    }

    /// Clamps saturation into a confident range and lifts brightness until ink reads on it.
    static func flattened(_ color: NSColor) -> NSColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
        color.usingColorSpace(.sRGB)?.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        saturation = min(max(saturation, 0.42), 0.74)
        brightness = max(brightness, 0.80)

        var result = NSColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
        // Blues and violets stay dark at full brightness, so trade saturation for lightness.
        while luminance(of: result) < minimumLuminance, saturation > 0.2 {
            brightness = min(1, brightness + 0.04)
            saturation -= 0.04
            result = NSColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
        }
        return result
    }

    /// The day land deepened for dark mode: same hue, low brightness, so cream ink reads on it
    /// and the panel stays dark rather than a bright field beside black.
    static func nightLand(from color: NSColor) -> NSColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0
        color.usingColorSpace(.sRGB)?.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)
        return NSColor(hue: hue, saturation: min(max(saturation, 0.35), 0.6), brightness: 0.36, alpha: 1)
    }

    static let defaultLand = NSColor(srgbRed: 0x8E / 255, green: 0xD4 / 255, blue: 0x62 / 255, alpha: 1)

    static func luminance(of color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.sRGB) else { return 0 }
        func channel(_ value: CGFloat) -> CGFloat {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(rgb.redComponent) + 0.7152 * channel(rgb.greenComponent) + 0.0722 * channel(rgb.blueComponent)
    }
}

@MainActor
extension ArtworkCache {
    /// The land colour for a piece of album art, computed once per URL.
    func landColor(for url: URL) async -> NSColor? {
        if let cached = LandColorStore.shared.colors[url] {
            return cached
        }
        guard let image = await image(for: url) else { return nil }
        let color = ArtworkTint.landColor(for: image)
        LandColorStore.shared.colors[url] = .some(color)
        return color
    }
}

@MainActor
private final class LandColorStore {
    static let shared = LandColorStore()
    var colors: [URL: NSColor?] = [:]
}
