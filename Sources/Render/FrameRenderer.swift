import AppKit
import CoreGraphics

enum FrameRenderer {
    /// 生成带透明照片窗口的程序化边框（纸张 + 文字 + 内阴影）。
    static func makeFrame(size: CGSize, frame: LookFrame, lookName: String) -> CGImage? {
        let width = max(2, Int(size.width.rounded()))
        let height = max(2, Int(size.height.rounded()))
        guard width > 40, height > 40 else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext.emulsionBitmap(width: width,
                                                 height: height,
                                                 colorSpace: colorSpace) else {
            return nil
        }

        let paper = NSColor.fromHex(frame.matte) ?? .white
        let ink = NSColor.fromHex(frame.ink) ?? .black

        let side = max(10, size.width * 0.045)
        let top = side
        let bottom = max(28, size.height * 0.11)

        // 纸张底色
        ctx.setFillColor(paper.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))

        // 透明照片窗口（CGContext 原点在左下）
        let window = CGRect(
            x: side,
            y: bottom,
            width: size.width - side * 2,
            height: size.height - top - bottom
        )
        ctx.clear(window)

        if frame.innerShadow {
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.18).cgColor)
            ctx.setLineWidth(max(1, size.width * 0.002))
            ctx.stroke(window)

            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(window.insetBy(dx: -1, dy: -1))
        }

        // 文字
        ctx.withAppKitDrawing {
            let baseSize = max(12, size.height * 0.030)
            let caption = frame.caption.replacingOccurrences(of: "{lookName}", with: lookName)
            let captionFont = NSFont(name: "Snell Roundhand", size: baseSize)
                ?? NSFont.systemFont(ofSize: baseSize, weight: .semibold)
            let captionAttrs: [NSAttributedString.Key: Any] = [
                .font: captionFont,
                .foregroundColor: ink
            ]
            (caption as NSString).draw(
                at: NSPoint(x: side * 1.1, y: bottom * 0.36),
                withAttributes: captionAttrs
            )

            if !frame.brand.isEmpty {
                let brandFont = NSFont.systemFont(ofSize: max(9, baseSize * 0.72), weight: .medium)
                let brandAttrs: [NSAttributedString.Key: Any] = [
                    .font: brandFont,
                    .foregroundColor: ink.withAlphaComponent(0.55)
                ]
                let brandSize = (frame.brand as NSString).size(withAttributes: brandAttrs)
                (frame.brand as NSString).draw(
                    at: NSPoint(x: size.width - side * 1.1 - brandSize.width,
                                y: bottom * 0.36),
                    withAttributes: brandAttrs
                )
            }
        }

        return ctx.makeImage()
    }
}

extension CGContext {
    static func emulsionBitmap(width: Int,
                               height: Int,
                               colorSpace: CGColorSpace = CGColorSpaceCreateDeviceRGB()) -> CGContext? {
        CGContext(data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    func withAppKitDrawing(_ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: self, flipped: false)
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
}
