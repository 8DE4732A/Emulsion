import SwiftUI
import AppKit

extension NSColor {
    static func fromHex(_ hex: String) -> NSColor? {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let intValue = UInt64(value, radix: 16) else { return nil }
        let r = CGFloat((intValue >> 16) & 0xFF) / 255.0
        let g = CGFloat((intValue >> 8) & 0xFF) / 255.0
        let b = CGFloat(intValue & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}

extension Color {
    init(hex: String) {
        if let color = NSColor.fromHex(hex) {
            self.init(nsColor: color)
        } else {
            self = .gray
        }
    }
}
