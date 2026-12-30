import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case png
    case jpeg
    case heic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .heic: return "HEIC"
        }
    }

    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        }
    }

    var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        }
    }
}

struct ExportOptions {
    var format: ExportFormat = .png
    var quality: Double = 0.9
}

enum ExportService {
    enum ExportError: LocalizedError {
        case destinationUnavailable
        case finalizeFailed

        var errorDescription: String? {
            switch self {
            case .destinationUnavailable: return "无法创建导出文件"
            case .finalizeFailed: return "写入图片失败"
            }
        }
    }

    static func write(cgImage: CGImage,
                      sourceURL: URL?,
                      to url: URL,
                      options: ExportOptions) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            options.format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw ExportError.destinationUnavailable
        }

        var properties: [CFString: Any] = [:]
        if let sourceURL,
           let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
           let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            properties = meta
        }

        // 方向、尺寸以渲染结果为准
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyPixelWidth] = cgImage.width
        properties[kCGImagePropertyPixelHeight] = cgImage.height

        // 避免沿用原图 ICC 与渲染的 sRGB 不一致
        properties.removeValue(forKey: kCGImagePropertyProfileName)

        if options.format != .png {
            properties[kCGImageDestinationLossyCompressionQuality] = options.quality
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ExportError.finalizeFailed
        }
    }
}
