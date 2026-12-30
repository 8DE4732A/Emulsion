import Foundation

/// 可编辑的流水线参数；初始值来自 Look 预设。
struct PipelineSettings: Equatable {
    // 0 LUT
    var lutEnabled: Bool = true
    var lutIntensity: Double = 1
    var lutStrength: Double = 1

    // 1 柔焦
    var softFocusEnabled: Bool = false
    var softFocusStrength: Double = 1
    var softFocusWidthOffset: Double = 5
    var softFocusHeightOffset: Double = 5
    var softFocusColorMultiplier: Double = 0.9
    var softFocusMaskRadius: Double = 0.6

    // 2 色差
    var aberrationEnabled: Bool = false
    var aberrationStrength: Double = 1
    var aberrationBlur: Double = 0.02
    var aberrationFalloff: Double = 2

    // 3 暗角
    var vignetteEnabled: Bool = false
    var vignetteStrength: Double = 1
    var vignetteAlpha: Double = 0
    var vignetteStart: Double = 0.3
    var vignetteEnd: Double = 0.9

    // 4 漏光叠加
    var overlayEnabled: Bool = false
    var overlayStrength: Double = 1
    var overlayOpacity: Double = 1
    var overlayBlend: String = "screen"
    var overlayFile: String? = nil

    // 5 颗粒
    var grainEnabled: Bool = false
    var grainStrength: Double = 1
    var grainAmount: Double = 0
    var grainSize: Double = 20
    var grainNoiseFile: String? = nil

    // 6 时间水印
    var timestampEnabled: Bool = false
    var timestampStyle: TimestampStyle = .dotMatrix
    var timestampFormat: TimestampFormat = .date
    var timestampPosition: TimestampPosition = .bottomRight
    var timestampColor: String = "#FF8A3D"
    var timestampOpacity: Double = 0.9
    var timestampScale: Double = 0.75

    // 7 边框
    var frameEnabled: Bool = false
    var frameVariant: Int = 0

    var ratio: AspectRatio = .original

    /// -1 = 完整渲染；0...7 = 预览到该步骤
    var previewStage: Int = -1

    init() {}

    init(look: LookDefinition) {
        lutEnabled = look.lut != nil
        lutIntensity = look.lutIntensity

        if let s = look.softFocus {
            softFocusEnabled = true
            softFocusWidthOffset = s.widthOffset
            softFocusHeightOffset = s.heightOffset
            softFocusColorMultiplier = s.colorMultiplier
            softFocusMaskRadius = s.maskRadius
        }

        if let a = look.aberration {
            aberrationEnabled = true
            aberrationBlur = a.blur
            aberrationFalloff = a.falloff
        }

        vignetteEnabled = look.vignetteAlpha > 0.0001
        vignetteAlpha = look.vignetteAlpha
        vignetteStart = look.vignetteStart
        vignetteEnd = look.vignetteEnd

        if let o = look.overlay {
            overlayEnabled = true
            overlayOpacity = o.opacity
            overlayBlend = o.blend
            overlayFile = o.file
        }

        grainEnabled = look.grainAmount > 0.0001
        grainAmount = look.grainAmount
        grainSize = look.grainSize ?? 20
        grainNoiseFile = look.noiseFile

        frameEnabled = look.frame?.enabledByDefault ?? false
    }

    /// 生成用于渲染的 Look（参数已按开关归零/置空）。
    func effectiveLook(base: LookDefinition) -> LookDefinition {
        var look = base
        look.lutIntensity = lutEnabled ? lutIntensity : 0

        look.vignetteAlpha = vignetteEnabled ? vignetteAlpha : 0
        look.vignetteStart = vignetteStart
        look.vignetteEnd = vignetteEnd

        look.grainAmount = grainEnabled ? grainAmount : 0
        look.grainSize = grainSize
        look.noiseFile = grainNoiseFile

        look.softFocus = softFocusEnabled
            ? SoftFocusConfig(radius: base.softFocus?.radius ?? 0,
                              widthOffset: softFocusWidthOffset,
                              heightOffset: softFocusHeightOffset,
                              colorMultiplier: softFocusColorMultiplier,
                              maskRadius: softFocusMaskRadius)
            : nil

        look.aberration = aberrationEnabled
            ? AberrationConfig(blur: aberrationBlur, falloff: aberrationFalloff)
            : nil

        look.overlay = overlayEnabled
            ? OverlayConfig(file: overlayFile ?? base.overlay?.file ?? "",
                            blend: overlayBlend,
                            opacity: overlayOpacity)
            : nil

        look.frame?.enabledByDefault = frameEnabled

        return look
    }

    func adjustments() -> RenderAdjustments {
        RenderAdjustments(lookIntensity: lutStrength,
                          grain: grainStrength,
                          vignette: vignetteStrength,
                          softFocus: softFocusStrength,
                          aberration: aberrationStrength,
                          overlay: overlayStrength,
                          frameEnabled: frameEnabled,
                          frameVariant: frameVariant,
                          ratio: ratio,
                          stageLimit: previewStage)
    }
}
