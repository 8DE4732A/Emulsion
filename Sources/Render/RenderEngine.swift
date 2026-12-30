import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics

final class RenderEngine {
    private let context: CIContext
    private let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private var cubeCache: [String: CubeData] = [:]
    private let assetCache = NSCache<NSString, CIImage>()
    private let frameCache = NSCache<NSString, CIImage>()

    init() {
        context = CIContext(options: [
            .workingColorSpace: sRGB,
            .outputColorSpace: sRGB,
            .cacheIntermediates: true
        ])
    }

    func loadImage(url: URL) -> CIImage? {
        CIImage(contentsOf: url, options: [.applyOrientationProperty: true])
    }

    func render(image: CIImage,
                look: LookDefinition,
                adjustments: RenderAdjustments,
                timestamp: TimestampRenderConfig? = nil,
                maxDimension: CGFloat? = nil) -> CGImage? {
        var output = image
        let effectiveRatio = effectiveRatio(for: image, look: look, adjustments: adjustments)
        output = crop(output, ratio: effectiveRatio)

        let limit = adjustments.stageLimit
        func active(_ index: Int) -> Bool { limit < 0 || index <= limit }

        if active(0) {
            output = applyLUT(output, look: look, intensity: look.lutIntensity * adjustments.lookIntensity)
        }
        if active(1) {
            output = applySoftFocus(output, config: look.softFocus, strength: adjustments.softFocus)
        }
        if active(2) {
            output = applyAberration(output, config: look.aberration, strength: adjustments.aberration)
        }
        if active(3) {
            output = applyVignette(output,
                                   alpha: look.vignetteAlpha * adjustments.vignette,
                                   start: look.vignetteStart,
                                   end: look.vignetteEnd)
        }
        if active(4) {
            output = applyOverlay(output, config: look.overlay, strength: adjustments.overlay, look: look)
        }
        if active(5) {
            output = applyGrain(output, amount: look.grainAmount * adjustments.grain, look: look)
        }

        let frameActive = active(7)
            && adjustments.frameEnabled
            && (look.frame.map { $0.frameMode != .none } ?? false)

        if active(6), let timestamp {
            let extent = output.extent
            if let overlay = TimestampRenderer.makeOverlay(size: extent.size,
                                                           config: timestamp,
                                                           frameActive: frameActive) {
                let overlayImage = CIImage(cgImage: overlay)
                    .transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
                output = overlayImage.composited(over: output)
            }
        }

        if frameActive, let frame = look.frame {
            output = applyFrame(output, frame: frame, look: look, ratio: effectiveRatio, variant: adjustments.frameVariant)
        }

        return finish(output, maxDimension: maxDimension)
    }

    private func finish(_ image: CIImage, maxDimension: CGFloat?) -> CGImage? {
        var output = image
        if let maxDimension {
            let longest = max(output.extent.width, output.extent.height)
            if longest > maxDimension {
                let scale = maxDimension / longest
                output = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            }
        }

        let rect = output.extent.integral
        guard rect.width > 0, rect.height > 0 else { return nil }
        return context.createCGImage(output, from: rect)
    }

    // MARK: - Crop

    private func crop(_ image: CIImage, ratio: AspectRatio) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return image }

        var rect = extent
        if let target = ratio.value {
            let current = extent.width / extent.height
            if current > target {
                rect.size.width = extent.height * target
                rect.origin.x += (extent.width - rect.width) / 2
            } else if current < target {
                rect.size.height = extent.width / target
                rect.origin.y += (extent.height - rect.height) / 2
            }
        }

        let cropped = image.cropped(to: rect)
        return cropped.transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
    }

    // MARK: - LUT

    private func applyLUT(_ image: CIImage,
                          look: LookDefinition,
                          intensity: Double) -> CIImage {
        guard let cube = cube(for: look) else { return image }

        let filter = CIFilter.colorCubeWithColorSpace()
        filter.inputImage = image
        filter.cubeDimension = Float(cube.dimension)
        filter.cubeData = cube.data
        filter.colorSpace = sRGB
        guard let graded = filter.outputImage else { return image }

        let amount = max(0, min(1, intensity))
        return mix(image, with: graded, amount: amount)
    }

    /// amount 0 = base，1 = target；limit 用于保留各阶段的强度上限。
    private func mix(_ base: CIImage,
                     with target: CIImage,
                     amount: Double,
                     limit: Double = 1) -> CIImage {
        let value = max(0, min(limit, amount))
        guard value > 0.0001 else { return base }
        if value >= 0.999 { return target }

        let mix = CIFilter.dissolveTransition()
        mix.inputImage = base
        mix.targetImage = target
        mix.time = Float(value)
        return mix.outputImage ?? target
    }

    private func cube(for look: LookDefinition) -> CubeData? {
        guard let lut = look.lut else { return nil }
        let cacheKey = (look.baseURL?.path ?? "") + "|" + lut
        if let cached = cubeCache[cacheKey] { return cached }
        guard let url = assetURL(lut, look: look) else { return nil }
        guard let loaded = try? CubeLoader.load(url: url) else { return nil }
        cubeCache[cacheKey] = loaded
        return loaded
    }

    private func assetURL(_ name: String, look: LookDefinition) -> URL? {
        if let base = look.baseURL {
            let candidate = base.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        let nsPath = name as NSString
        let baseName = nsPath.deletingPathExtension
        let ext = nsPath.pathExtension
        if ext.isEmpty {
            return Bundle.main.url(forResource: baseName, withExtension: nil)
        }
        return Bundle.main.url(forResource: baseName, withExtension: ext)
    }

    private func assetImage(at url: URL) -> CIImage? {
        let key = url.path as NSString
        if let cached = assetCache.object(forKey: key) { return cached }
        guard let image = CIImage(contentsOf: url) else { return nil }
        assetCache.setObject(image, forKey: key)
        return image
    }

    /// 等比铺满目标区域并居中裁切，保留目标区域的坐标。
    private func cover(_ image: CIImage, to target: CGRect) -> CIImage {
        let source = image.extent
        guard source.width > 0, source.height > 0,
              target.width > 0, target.height > 0 else { return image }

        let scale = max(target.width / source.width, target.height / source.height)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let cropRect = CGRect(x: scaled.extent.midX - target.width / 2,
                              y: scaled.extent.midY - target.height / 2,
                              width: target.width,
                              height: target.height)
        return scaled
            .cropped(to: cropRect)
            .transformed(by: CGAffineTransform(translationX: target.minX - cropRect.minX,
                                               y: target.minY - cropRect.minY))
    }

    // MARK: - Soft focus

    private func applySoftFocus(_ image: CIImage,
                                config: SoftFocusConfig?,
                                strength: Double) -> CIImage {
        guard let config, strength > 0.001 else { return image }
        let extent = image.extent
        guard extent.width > 8, extent.height > 8 else { return image }

        let half = image.transformed(by: CGAffineTransform(scaleX: 0.5, y: 0.5))
        let radius = max(1.0, (config.widthOffset + config.heightOffset) * 0.5)
        let blurred = half
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: half.extent)
            .transformed(by: CGAffineTransform(scaleX: 2, y: 2))
            .cropped(to: extent)

        if let out = KernelLibrary.shared.softFocus(image,
                                                     blurred: blurred,
                                                     colorMultiplier: config.colorMultiplier,
                                                     maskRadius: config.maskRadius,
                                                     strength: strength) {
            return out
        }
        return image
    }

    // MARK: - Aberration

    private func applyAberration(_ image: CIImage,
                                 config: AberrationConfig?,
                                 strength: Double) -> CIImage {
        guard let config, strength > 0.001 else { return image }
        return KernelLibrary.shared.aberration(image,
                                               blur: config.blur,
                                               falloff: config.falloff,
                                               strength: strength) ?? image
    }

    // MARK: - Overlay

    private func applyOverlay(_ image: CIImage,
                              config: OverlayConfig?,
                              strength: Double,
                              look: LookDefinition) -> CIImage {
        guard let config, strength > 0.001 else { return image }
        guard let url = assetURL(config.file, look: look),
              let overlay = assetImage(at: url) else {
            return image
        }

        let target = image.extent
        guard target.width > 0, target.height > 0 else { return image }

        let positioned = cover(overlay, to: target)
        let blend = OverlayBlend(rawValue: config.blend.lowercased()) ?? .screen
        let blended = positioned.applyingFilter(blend.filterName, parameters: [
            kCIInputBackgroundImageKey: image
        ])
        return mix(image, with: blended, amount: config.opacity * strength, limit: 0.9)
    }

    // MARK: - Vignette

    private func applyVignette(_ image: CIImage,
                               alpha: Double,
                               start: Double,
                               end: Double) -> CIImage {
        guard alpha > 0.001 else { return image }

        if let out = KernelLibrary.shared.vignette(image,
                                                   alpha: alpha,
                                                   start: start,
                                                   end: end) {
            return out
        }

        // 兜底：系统内置暗角
        let filter = CIFilter.vignette()
        filter.inputImage = image
        filter.intensity = Float(max(0, min(2, alpha * 1.8)))
        filter.radius = Float(max(0.2, min(2, 1.4 - (start + end) * 0.4)))
        return filter.outputImage ?? image
    }

    // MARK: - Grain

    private func applyGrain(_ image: CIImage, amount: Double, look: LookDefinition) -> CIImage {
        guard amount > 0.001 else { return image }

        if let out = KernelLibrary.shared.grain(image, amount: amount) {
            return out
        }

        // 兜底：随机噪声 + overlay
        let extent = image.extent
        let noise = grainTexture(for: extent, look: look)
            ?? CIFilter.randomGenerator().outputImage?.cropped(to: extent)
        guard let noise else { return image }
        let mono = noise.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 0.0
        ])
        let blended = mono.applyingFilter("CIOverlayBlendMode", parameters: [
            kCIInputBackgroundImageKey: image
        ])

        return mix(image, with: blended, amount: amount * 0.45, limit: 0.5)
    }

    private func grainTexture(for extent: CGRect, look: LookDefinition) -> CIImage? {
        let size = min(max(look.grainSize ?? 20, 0), 100)
        let scale = CGFloat(1.0 + size * 0.03)
        guard let url = assetURL(look.noiseFile ?? "noise.png", look: look),
              let noise = assetImage(at: url) else {
            return nil
        }
        let scaled = noise.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let softened = scaled
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.8])
            .cropped(to: scaled.extent)
        let tiled = softened.applyingFilter("CIAffineTile", parameters: [
            kCIInputTransformKey: CGAffineTransform.identity
        ])
        return tiled.cropped(to: extent)
    }

    // MARK: - Frame

    private func applyFrame(_ image: CIImage,
                            frame: LookFrame,
                            look: LookDefinition,
                            ratio: AspectRatio,
                            variant: Int) -> CIImage {
        if frame.frameMode == .asset, let assets = frame.assets, !assets.isEmpty {
            let key = ratio.label
            let list = assets[key] ?? assets["default"] ?? assets.values.first ?? []
            if !list.isEmpty {
                let file = list[abs(variant) % list.count]
                if let url = assetURL(file, look: look),
                   let asset = assetImage(at: url) {
                    return cover(asset, to: image.extent).composited(over: image)
                }
            }
        }

        let size = image.extent.size
        let cacheKey = "\(Int(size.width))x\(Int(size.height))|\(look.name)|\(frame.matte)|\(frame.ink)|\(frame.caption)|\(frame.brand)|\(frame.innerShadow)" as NSString
        let frameImage: CIImage
        if let cached = frameCache.object(forKey: cacheKey) {
            frameImage = cached
        } else {
            guard let cg = FrameRenderer.makeFrame(size: size, frame: frame, lookName: look.name) else {
                return image
            }
            frameImage = CIImage(cgImage: cg)
            frameCache.setObject(frameImage, forKey: cacheKey)
        }
        return frameImage
            .transformed(by: CGAffineTransform(translationX: image.extent.minX,
                                               y: image.extent.minY))
            .composited(over: image)
    }

    private func effectiveRatio(for image: CIImage,
                                look: LookDefinition,
                                adjustments: RenderAdjustments) -> AspectRatio {
        if adjustments.ratio == .original,
           let frame = look.frame,
           frame.frameMode == .asset {
            return image.extent.width >= image.extent.height ? .ratio3x2 : .ratio2x3
        }
        return adjustments.ratio
    }

    func renderOriginal(image: CIImage,
                        look: LookDefinition,
                        adjustments: RenderAdjustments,
                        maxDimension: CGFloat? = nil) -> CGImage? {
        let output = crop(image,
                          ratio: effectiveRatio(for: image, look: look, adjustments: adjustments))
        return finish(output, maxDimension: maxDimension)
    }
}
