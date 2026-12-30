import Foundation

struct LookEntry {
    let look: LookDefinition
}

enum LookLibraryError: LocalizedError {
    case invalidManifest(String)
    case missingLUT(String)
    case copyFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidManifest(let reason): return "Look 清单无效：\(reason)"
        case .missingLUT(let name): return "缺少 LUT 文件：\(name)"
        case .copyFailed(let reason): return "复制失败：\(reason)"
        }
    }
}

enum LookLibrary {
    static var looksDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent("Emulsion/Looks", isDirectory: true)
    }

    // MARK: - Load

    static func loadBuiltIn() -> [LookDefinition] {
        guard let url = Bundle.main.url(forResource: "looks", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let looks = try? JSONDecoder().decode([LookDefinition].self, from: data) else {
            return []
        }
        return looks
    }

    static func all() -> [LookDefinition] {
        loadBuiltIn() + loadCustom().map(\.look)
    }

    static func loadCustom() -> [LookEntry] {
        let dir = looksDirectory
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var entries: [LookEntry] = []
        for item in items where item.hasDirectoryPath {
            let manifest = item.appendingPathComponent("look.json")
            guard let data = try? Data(contentsOf: manifest),
                  var def = try? JSONDecoder().decode(LookDefinition.self, from: data) else {
                continue
            }
            def.baseURL = item
            entries.append(LookEntry(look: def))
        }
        return entries.sorted {
            $0.look.name.localizedCaseInsensitiveCompare($1.look.name) == .orderedAscending
        }
    }

    // MARK: - Import

    @discardableResult
    static func importCube(_ url: URL, name: String?) throws -> LookEntry {
        try ensureDirectory()
        let id = newID()
        let dir = looksDirectory.appendingPathComponent(id, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let destination = dir.appendingPathComponent("look.cube")
        try copyItem(at: url, to: destination)

        let display = (name?.isEmpty == false) ? name! : url.deletingPathExtension().lastPathComponent
        let look = LookDefinition(
            id: id,
            name: display,
            subtitle: "导入的 LUT",
            lut: "look.cube",
            lutIntensity: 1,
            vignetteAlpha: 0,
            vignetteStart: 0.3,
            vignetteEnd: 0.9,
            grainAmount: 0,
            softFocus: nil,
            aberration: nil,
            overlay: nil,
            frame: nil,
            swatch: ["#D8A25C", "#2B2B31"]
        )
        return try persist(look, in: dir)
    }

    @discardableResult
    static func importFolder(_ url: URL) throws -> LookEntry {
        let manifest = url.appendingPathComponent("look.json")
        guard let data = try? Data(contentsOf: manifest),
              var look = try? JSONDecoder().decode(LookDefinition.self, from: data) else {
            throw LookLibraryError.invalidManifest("找不到 look.json 或 JSON 无法解析")
        }

        if let lut = look.lut {
            let lutURL = url.appendingPathComponent(lut)
            guard FileManager.default.fileExists(atPath: lutURL.path) else {
                throw LookLibraryError.missingLUT(lut)
            }
        }

        try ensureDirectory()
        look.id = newID()
        look.baseURL = nil

        let dir = looksDirectory.appendingPathComponent(look.id, isDirectory: true)
        try copyItem(at: url, to: dir)
        return try persist(look, in: dir)
    }

    static func delete(_ entry: LookEntry) throws {
        guard let directory = entry.look.baseURL else { return }
        try FileManager.default.removeItem(at: directory)
    }

    // MARK: - Private

    private static func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: looksDirectory,
                                                withIntermediateDirectories: true)
    }

    private static func copyItem(at source: URL, to destination: URL) throws {
        do {
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            throw LookLibraryError.copyFailed(error.localizedDescription)
        }
    }

    private static func persist(_ look: LookDefinition, in directory: URL) throws -> LookEntry {
        try writeManifest(look, to: directory)
        var stored = look
        stored.baseURL = directory
        return LookEntry(look: stored)
    }

    private static func newID() -> String {
        "custom-" + UUID().uuidString.prefix(8).lowercased()
    }

    private static func writeManifest(_ look: LookDefinition, to dir: URL) throws {
        var copy = look
        copy.baseURL = nil
        let data = try JSONEncoder().encode(copy)
        try data.write(to: dir.appendingPathComponent("look.json"))
    }
}
