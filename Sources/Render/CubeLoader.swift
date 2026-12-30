import Foundation

struct CubeData {
    let dimension: Int
    let data: Data
}

enum CubeLoader {
    enum LoadError: LocalizedError {
        case unreadable(String)
        case invalid(String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let path): return "无法读取 LUT：\(path)"
            case .invalid(let reason): return "LUT 格式错误：\(reason)"
            }
        }
    }

    static func load(url: URL) throws -> CubeData {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw LoadError.unreadable(url.lastPathComponent)
        }

        var dimension = 0
        var values: [Float] = []
        values.reserveCapacity(33 * 33 * 33 * 4)

        for rawLine in text.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("LUT_3D_SIZE") {
                dimension = Int(line.split(separator: " ").last ?? "0") ?? 0
                continue
            }
            if line.hasPrefix("TITLE") || line.hasPrefix("DOMAIN_MIN") || line.hasPrefix("DOMAIN_MAX") {
                continue
            }

            let parts = line.split(separator: " ")
            guard parts.count >= 3,
                  let r = Float(parts[0]),
                  let g = Float(parts[1]),
                  let b = Float(parts[2]) else { continue }

            values.append(r)
            values.append(g)
            values.append(b)
            values.append(1.0)
        }

        guard dimension > 1 else {
            throw LoadError.invalid("缺少 LUT_3D_SIZE")
        }
        let expected = dimension * dimension * dimension * 4
        guard values.count == expected else {
            throw LoadError.invalid("数据量 \(values.count) != \(expected)")
        }

        let data = values.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
        return CubeData(dimension: dimension, data: data)
    }
}
