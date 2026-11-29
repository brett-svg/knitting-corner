import SwiftUI

/// Turns the backend's CSS gradient swatch into colors SwiftUI can draw.
nonisolated enum Swatch {
    /// The `#RRGGBB` stops in a CSS gradient, in order. Empty if none are found.
    static func hexes(fromCSS css: String) -> [String] {
        css.matches(of: /#([0-9a-fA-F]{6})\b/).map { String($0.output.1).uppercased() }
    }

    /// RGB components (0–1) for a six-digit hex string, with or without `#`.
    static func rgb(_ hex: String) -> (red: Double, green: Double, blue: Double)? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255,
                Double((value >> 8) & 0xFF) / 255,
                Double(value & 0xFF) / 255)
    }

    /// Hue (0–1) of the middle stop, for ordering the palette view like a color wheel.
    /// Near-grays get a hue past 1 so they collect at the end.
    static func hue(of hexes: [String]) -> Double {
        guard !hexes.isEmpty, let (r, g, b) = rgb(hexes[hexes.count / 2]) else { return 2 }
        let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
        guard delta > 0.08 else { return 1.5 + (1 - maxC) * 0.4 }  // grays: light to dark
        var hue: Double
        switch maxC {
        case r: hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        case g: hue = (b - r) / delta + 2
        default: hue = (r - g) / delta + 4
        }
        hue /= 6
        return hue < 0 ? hue + 1 : hue
    }
}

extension Swatch {
    /// A diagonal gradient through the swatch colors, or a soft neutral when there are none.
    static func gradient(_ hexes: [String]) -> LinearGradient {
        let colors = hexes.compactMap(rgb).map { Color(red: $0.red, green: $0.green, blue: $0.blue) }
        return LinearGradient(
            colors: colors.isEmpty ? [Color(.systemGray5), Color(.systemGray3)] : colors,
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}
