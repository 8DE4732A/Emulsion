import Foundation
import ImageIO

enum TimestampFormat: String, CaseIterable, Identifiable {
    case date
    case dateTime

    var id: String { rawValue }
    var label: String {
        switch self {
        case .date: return "日期"
        case .dateTime: return "日期+时间"
        }
    }
}

enum TimestampStyle: String, CaseIterable, Identifiable {
    case dotMatrix
    case sevenSegment

    var id: String { rawValue }
    var label: String {
        switch self {
        case .dotMatrix: return "点阵 LED（自绘）"
        case .sevenSegment: return "数码管（自绘）"
        }
    }

    static func fromCLI(_ name: String) -> TimestampStyle {
        switch name.lowercased() {
        case "seven", "sevensegment": return .sevenSegment
        default: return .dotMatrix
        }
    }
}

enum TimestampPosition: String, CaseIterable, Identifiable {
    case bottomRight
    case bottomLeft
    case topRight

    var id: String { rawValue }
    var label: String {
        switch self {
        case .bottomRight: return "右下"
        case .bottomLeft: return "左下"
        case .topRight: return "右上"
        }
    }
}

struct TimestampRenderConfig {
    var text: String
    var position: TimestampPosition
    var style: TimestampStyle
    var colorHex: String
    var opacity: Double
    var scale: Double
}

enum ImageMetadata {
    private static func formatter(_ pattern: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = pattern
        return formatter
    }

    private static let exifFormatter = formatter("yyyy:MM:dd HH:mm:ss")
    private static let outputFormatters: [TimestampFormat: DateFormatter] = [
        .date: formatter("yy MM dd"),
        .dateTime: formatter("yy MM dd HH:mm")
    ]

    static func timestampText(for url: URL, format: TimestampFormat) -> String? {
        guard let date = captureDate(url) ?? fileDate(url),
              let formatter = outputFormatters[format] else { return nil }
        return formatter.string(from: date)
    }

    static func captureDate(_ url: URL) -> Date? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]

        let candidates: [String?] = [
            exif?[kCGImagePropertyExifDateTimeOriginal] as? String,
            exif?[kCGImagePropertyExifDateTimeDigitized] as? String,
            tiff?[kCGImagePropertyTIFFDateTime] as? String
        ]

        let formatter = exifFormatter
        for candidate in candidates {
            if let text = candidate, let date = formatter.date(from: text) {
                return date
            }
        }
        return nil
    }

    static func fileDate(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.creationDate] as? Date
    }
}
