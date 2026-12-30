import Foundation
import CoreGraphics

enum FrameMode: String {
    case asset
    case procedural
    case none
}

struct LookFrame: Codable, Hashable {
    var enabledByDefault: Bool
    var mode: String
    var caption: String
    var brand: String
    var matte: String
    var ink: String
    var innerShadow: Bool
    var assets: [String: [String]]? = nil
    var pick: String? = nil

    var frameMode: FrameMode {
        FrameMode(rawValue: mode.lowercased()) ?? .procedural
    }
}

enum OverlayBlend: String, CaseIterable, Identifiable {
    case normal
    case multiply
    case screen
    case overlay
    case softlight
    case hardlight
    case difference

    var id: String { rawValue }

    var filterName: String {
        switch self {
        case .normal: return "CISourceOverCompositing"
        case .multiply: return "CIMultiplyBlendMode"
        case .screen: return "CIScreenBlendMode"
        case .overlay: return "CIOverlayBlendMode"
        case .softlight: return "CISoftLightBlendMode"
        case .hardlight: return "CIHardLightBlendMode"
        case .difference: return "CIDifferenceBlendMode"
        }
    }
}

struct SoftFocusConfig: Codable, Hashable {
    var radius: Double
    var widthOffset: Double
    var heightOffset: Double
    var colorMultiplier: Double
    var maskRadius: Double
}

struct AberrationConfig: Codable, Hashable {
    var blur: Double
    var falloff: Double
}

struct OverlayConfig: Codable, Hashable {
    var file: String
    var blend: String
    var opacity: Double
}

struct LookDefinition: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var subtitle: String
    var lut: String?
    var lutIntensity: Double
    var vignetteAlpha: Double
    var vignetteStart: Double
    var vignetteEnd: Double
    var grainAmount: Double
    var grainSize: Double? = nil
    var noiseFile: String? = nil
    var softFocus: SoftFocusConfig?
    var aberration: AberrationConfig?
    var overlay: OverlayConfig?
    var frame: LookFrame?
    var swatch: [String]
    /// 自定义 Look 的资源目录（仅运行时，不写入 manifest）
    var baseURL: URL? = nil
}

enum AspectRatio: String, CaseIterable, Identifiable {
    case original
    case ratio2x3
    case ratio3x2
    case ratio1x1

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: return "原始"
        case .ratio2x3: return "2:3"
        case .ratio3x2: return "3:2"
        case .ratio1x1: return "1:1"
        }
    }

    /// 目标宽高比；nil 表示保持原始比例。
    var value: CGFloat? {
        switch self {
        case .original: return nil
        case .ratio2x3: return 2.0 / 3.0
        case .ratio3x2: return 3.0 / 2.0
        case .ratio1x1: return 1.0
        }
    }
}

struct RenderAdjustments: Equatable {
    var lookIntensity: Double = 1
    var grain: Double = 1
    var vignette: Double = 1
    var softFocus: Double = 1
    var aberration: Double = 1
    var overlay: Double = 1
    var frameEnabled: Bool = true
    var frameVariant: Int = 0
    var ratio: AspectRatio = .original
    /// -1 = 完整链路；0...7 = 只渲染到该步骤
    var stageLimit: Int = -1
}
