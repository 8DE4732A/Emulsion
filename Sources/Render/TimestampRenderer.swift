import AppKit
import CoreGraphics

enum TimestampRenderer {
    static func makeOverlay(size: CGSize,
                            config: TimestampRenderConfig,
                            frameActive: Bool) -> CGImage? {
        let width = Int(size.width.rounded())
        let height = Int(size.height.rounded())
        guard width > 20, height > 20 else { return nil }

        let insetSide = size.width * (frameActive ? 0.09 : 0.04)
        let insetBottom = frameActive
            ? size.height * (config.position == .topRight ? 0.06 : 0.14)
            : size.width * (config.position == .topRight ? 0.03 : 0.035)

        guard let ctx = CGContext.emulsionBitmap(width: width,
                                                 height: height,
                                                 colorSpace: CGColorSpaceCreateDeviceRGB()) else {
            return nil
        }

        let color = (NSColor.fromHex(config.colorHex) ?? .orange)
            .withAlphaComponent(max(0, min(1, config.opacity)))

        switch config.style {
        case .dotMatrix:
            drawDotMatrix(ctx: ctx,
                          text: config.text,
                          size: size,
                          position: config.position,
                          color: color,
                          scale: config.scale,
                          insetSide: insetSide,
                          insetBottom: insetBottom)
        case .sevenSegment:
            drawSevenSegment(ctx: ctx,
                             text: config.text,
                             size: size,
                             position: config.position,
                             color: color,
                             scale: config.scale,
                             insetSide: insetSide,
                             insetBottom: insetBottom)
        }

        return ctx.makeImage()
    }

    // MARK: - Layout

    /// 根据水印位置计算内容左下角坐标。
    private static func origin(size: CGSize,
                               position: TimestampPosition,
                               insetSide: CGFloat,
                               insetBottom: CGFloat,
                               contentWidth: CGFloat,
                               contentHeight: CGFloat) -> CGPoint {
        let x = position == .bottomLeft
            ? insetSide
            : size.width - insetSide - contentWidth
        let y = position == .topRight
            ? size.height - insetBottom - contentHeight
            : insetBottom
        return CGPoint(x: x, y: y)
    }

    // MARK: - Dot matrix

    private static let dotGlyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"]
    ]

    private static func drawDotMatrix(ctx: CGContext,
                                      text: String,
                                      size: CGSize,
                                      position: TimestampPosition,
                                      color: NSColor,
                                      scale: Double,
                                      insetSide: CGFloat,
                                      insetBottom: CGFloat) {
        let fontSize = max(12, size.width * 0.028 * scale)
        let pitch = fontSize / 7.0
        let radius = pitch * 0.42
        let charGap = pitch * 1.2
        let spaceWidth = pitch * 2.4
        let dotWidth = pitch * 1.6
        let italic = fontSize * 0.09
        let highlightColor = (color.blended(withFraction: 0.30, of: .white) ?? color)
            .withAlphaComponent(color.alphaComponent * 0.55)

        func width(of char: Character) -> CGFloat {
            if char == " " { return spaceWidth }
            if char == ":" || char == "." { return dotWidth }
            return 5 * pitch
        }

        let chars = Array(text)
        let total = chars.reduce(CGFloat.zero) { $0 + width(of: $1) }
            + charGap * CGFloat(max(0, chars.count - 1))
        let start = origin(size: size,
                           position: position,
                           insetSide: insetSide,
                           insetBottom: insetBottom,
                           contentWidth: total,
                           contentHeight: fontSize)
        let xStart = start.x
        let yBase = start.y

        func brightness(_ index: Int, _ col: Int, _ row: Int) -> CGFloat {
            var h = UInt32(truncatingIfNeeded: index &* 73856093)
                ^ UInt32(truncatingIfNeeded: col &* 19349663)
                ^ UInt32(truncatingIfNeeded: row &* 83492791)
            h ^= h >> 13
            h = h &* 1274126177
            return 0.82 + CGFloat(h & 0xFF) / 255.0 * 0.18
        }

        func drawDots(highlight: Bool) {
            var x = xStart
            for (index, char) in chars.enumerated() {
                if let glyph = dotGlyphs[char] {
                    for (row, line) in glyph.enumerated() {
                        let rowShift = italic * CGFloat(6 - row) / 6.0
                        for (col, bit) in line.enumerated() where bit == "1" {
                            let value = brightness(index, col, row)
                            let cx = x + CGFloat(col) * pitch + pitch / 2 + rowShift
                            let cy = yBase + CGFloat(6 - row) * pitch + pitch / 2
                            let rect = CGRect(x: cx - radius, y: cy - radius,
                                              width: radius * 2, height: radius * 2)
                            ctx.setFillColor(color.withAlphaComponent(
                                color.alphaComponent * value).cgColor)
                            ctx.fillEllipse(in: rect)
                            if highlight {
                                let r = radius * 0.48
                                ctx.setFillColor(highlightColor.cgColor)
                                ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r,
                                                           width: r * 2, height: r * 2))
                            }
                        }
                    }
                } else if char == ":" {
                    for row in [2, 5] {
                        let cx = x + dotWidth / 2
                        let cy = yBase + CGFloat(6 - row) * pitch + pitch / 2
                        let rect = CGRect(x: cx - radius, y: cy - radius,
                                          width: radius * 2, height: radius * 2)
                        ctx.setFillColor(color.cgColor)
                        ctx.fillEllipse(in: rect)
                    }
                } else if char == "." {
                    let cx = x + dotWidth / 2
                    let cy = yBase + pitch * 0.5
                    let rect = CGRect(x: cx - radius, y: cy - radius,
                                      width: radius * 2, height: radius * 2)
                    ctx.setFillColor(color.cgColor)
                    ctx.fillEllipse(in: rect)
                }
                x += width(of: char) + (index < chars.count - 1 ? charGap : 0)
            }
        }

        // 辉光层
        ctx.saveGState()
        ctx.setShadow(offset: .zero,
                      blur: fontSize * 0.28,
                      color: color.withAlphaComponent(0.55).cgColor)
        drawDots(highlight: false)
        ctx.restoreGState()

        // 实心点阵 + 高光核心
        drawDots(highlight: true)
    }

    // MARK: - Seven segment


    private static func drawSevenSegment(ctx: CGContext,
                                         text: String,
                                         size: CGSize,
                                         position: TimestampPosition,
                                         color: NSColor,
                                         scale: Double,
                                         insetSide: CGFloat,
                                         insetBottom: CGFloat) {
        let fontSize = max(14, size.width * 0.030 * scale)
        let thickness = fontSize * 0.13
        let digitWidth = fontSize * 0.60
        let gap = fontSize * 0.12
        let spaceWidth = fontSize * 0.32
        let dotWidth = fontSize * 0.22

        func width(of char: Character) -> CGFloat {
            if char == " " { return spaceWidth }
            if char == ":" || char == "." { return dotWidth }
            return digitWidth
        }

        let chars = Array(text)
        let total = chars.reduce(CGFloat.zero) { $0 + width(of: $1) }
            + gap * CGFloat(max(0, chars.count - 1))
        let start = origin(size: size,
                           position: position,
                           insetSide: insetSide,
                           insetBottom: insetBottom,
                           contentWidth: total,
                           contentHeight: fontSize)
        let xStart = start.x
        let y = start.y

        let segments = segmentRects(x: 0, y: 0, width: digitWidth, height: fontSize, thickness: thickness)

        func drawAll() {
            var x = xStart
            for (index, char) in chars.enumerated() {
                if let digit = char.wholeNumberValue {
                    for segment in activeSegments(digit) {
                        let rect = segments[segment].offsetBy(dx: x, dy: y)
                        ctx.addPath(CGPath(roundedRect: rect,
                                           cornerWidth: thickness * 0.32,
                                           cornerHeight: thickness * 0.32,
                                           transform: nil))
                        ctx.fillPath()
                    }
                } else if char == ":" {
                    let r = thickness * 0.75
                    ctx.fillEllipse(in: CGRect(x: x + dotWidth / 2 - r,
                                               y: y + fontSize * 0.32 - r,
                                               width: r * 2, height: r * 2))
                    ctx.fillEllipse(in: CGRect(x: x + dotWidth / 2 - r,
                                               y: y + fontSize * 0.68 - r,
                                               width: r * 2, height: r * 2))
                } else if char == "." {
                    let r = thickness * 0.75
                    ctx.fillEllipse(in: CGRect(x: x + dotWidth / 2 - r,
                                               y: y - r * 0.2,
                                               width: r * 2, height: r * 2))
                }
                x += width(of: char) + (index < chars.count - 1 ? gap : 0)
            }
        }

        // 辉光
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        ctx.setShadow(offset: .zero,
                      blur: fontSize * 0.45,
                      color: color.withAlphaComponent(0.55).cgColor)
        drawAll()
        ctx.restoreGState()

        // 实心
        ctx.setFillColor(color.cgColor)
        drawAll()
    }

    private static func activeSegments(_ digit: Int) -> [Int] {
        switch digit {
        case 0: return [0, 1, 2, 3, 4, 5]
        case 1: return [1, 2]
        case 2: return [0, 1, 6, 4, 3]
        case 3: return [0, 1, 6, 2, 3]
        case 4: return [5, 6, 1, 2]
        case 5: return [0, 5, 6, 2, 3]
        case 6: return [0, 5, 6, 4, 3, 2]
        case 7: return [0, 1, 2]
        case 8: return [0, 1, 2, 3, 4, 5, 6]
        case 9: return [0, 1, 2, 3, 5, 6]
        default: return []
        }
    }

    /// 0=a 1=b 2=c 3=d 4=e 5=f 6=g
    private static func segmentRects(x: CGFloat,
                                     y: CGFloat,
                                     width: CGFloat,
                                     height: CGFloat,
                                     thickness: CGFloat) -> [CGRect] {
        let t = thickness
        return [
            CGRect(x: x + t * 0.9, y: y + height - t, width: width - t * 1.8, height: t),          // a
            CGRect(x: x + width - t, y: y + height / 2 + t * 0.55, width: t, height: height / 2 - t * 1.1), // b
            CGRect(x: x + width - t, y: y + t * 0.55, width: t, height: height / 2 - t * 1.1),      // c
            CGRect(x: x + t * 0.9, y: y, width: width - t * 1.8, height: t),                       // d
            CGRect(x: x, y: y + t * 0.55, width: t, height: height / 2 - t * 1.1),                  // e
            CGRect(x: x, y: y + height / 2 + t * 0.55, width: t, height: height / 2 - t * 1.1),     // f
            CGRect(x: x + t * 0.9, y: y + (height - t) / 2, width: width - t * 1.8, height: t)      // g
        ]
    }
}
