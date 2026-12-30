import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation

final class KernelLibrary {
    static let shared = KernelLibrary()

    private var vignetteKernel: CIColorKernel?
    private var softFocusKernel: CIColorKernel?
    private var grainKernel: CIKernel?
    private var aberrationKernel: CIKernel?

    private init() {
        guard let data = Self.libraryData() else { return }
        vignetteKernel = try? CIColorKernel(functionName: "emulsionVignette",
                                            fromMetalLibraryData: data)
        softFocusKernel = try? CIColorKernel(functionName: "emulsionSoftFocus",
                                             fromMetalLibraryData: data)
        grainKernel = try? CIKernel(functionName: "emulsionGrain",
                                    fromMetalLibraryData: data)
        aberrationKernel = try? CIKernel(functionName: "emulsionAberration",
                                         fromMetalLibraryData: data)
    }

    private static func libraryData() -> Data? {
        for name in ["Kernels.ci", "default"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "metallib"),
               let data = try? Data(contentsOf: url) {
                return data
            }
        }
        return nil
    }

    var hasVignette: Bool { vignetteKernel != nil }
    var hasGrain: Bool { grainKernel != nil }
    var hasSoftFocus: Bool { softFocusKernel != nil }
    var hasAberration: Bool { aberrationKernel != nil }

    func vignette(_ image: CIImage,
                  color: CIColor = CIColor(red: 0, green: 0, blue: 0),
                  alpha: Double,
                  start: Double,
                  end: Double) -> CIImage? {
        guard let kernel = vignetteKernel else { return nil }
        let extent = image.extent
        return kernel.apply(extent: extent, arguments: [
            image,
            CIVector(x: color.red, y: color.green, z: color.blue, w: color.alpha),
            Float(alpha),
            Float(start),
            Float(end),
            CIVector(x: extent.width, y: extent.height)
        ])
    }

    func softFocus(_ image: CIImage,
                   blurred: CIImage,
                   colorMultiplier: Double,
                   maskRadius: Double,
                   strength: Double) -> CIImage? {
        guard let kernel = softFocusKernel else { return nil }
        let extent = image.extent
        return kernel.apply(extent: extent, arguments: [
            image,
            blurred,
            CIVector(x: extent.width, y: extent.height),
            Float(colorMultiplier),
            Float(maskRadius),
            Float(max(0, min(1, strength)))
        ])
    }

    func aberration(_ image: CIImage,
                    blur: Double,
                    falloff: Double,
                    strength: Double) -> CIImage? {
        guard let kernel = aberrationKernel, strength > 0.001 else { return nil }
        let extent = image.extent
        let k = blur * strength * falloff * 0.05
        let pad = CGFloat(0.5 * k * max(extent.width, extent.height) + 4)
        return kernel.apply(extent: extent,
                            roiCallback: { _, rect in rect.insetBy(dx: -pad, dy: -pad) },
                            arguments: [
                                image,
                                CIVector(x: extent.width, y: extent.height),
                                Float(blur * strength),
                                Float(falloff)
                            ])
    }

    func grain(_ image: CIImage, amount: Double) -> CIImage? {
        guard amount > 0.001, let kernel = grainKernel else { return nil }
        let extent = image.extent
        guard let noise = CIFilter.randomGenerator().outputImage?.cropped(to: extent) else {
            return nil
        }
        return kernel.apply(extent: extent,
                            roiCallback: { _, rect in rect },
                            arguments: [image, noise, Float(amount)])
    }
}
