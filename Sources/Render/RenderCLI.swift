import AppKit
import Foundation

/// 无 GUI 入口，便于自动化验证与批量导入：
///   Emulsion --render <image> <lookID> <output.png>
///   Emulsion --import-cube <file.cube> [name]
///   Emulsion --import-look <folder>
///   Emulsion --list-looks
enum RenderCLI {
    static func runIfRequested() {
        let args = CommandLine.arguments

        if args.contains("--list-looks") {
            listLooks()
            exit(0)
        }

        if let index = args.firstIndex(of: "--import-cube") {
            guard args.count > index + 1 else {
                fail("用法: --import-cube <file.cube> [name]")
            }
            let url = URL(fileURLWithPath: args[index + 1])
            let name: String? = (args.count > index + 2 && !args[index + 2].hasPrefix("--"))
                ? args[index + 2] : nil
            do {
                let entry = try LookLibrary.importCube(url, name: name)
                print("imported \(entry.look.id) \(entry.look.name)")
                exit(0)
            } catch {
                fail("导入失败: \(error.localizedDescription)")
            }
        }

        if let index = args.firstIndex(of: "--delete-look") {
            guard args.count > index + 1 else {
                fail("用法: --delete-look <lookID>")
            }
            let lookID = args[index + 1]
            guard let entry = LookLibrary.loadCustom().first(where: { $0.look.id == lookID }) else {
                fail("找不到自定义 Look: \(lookID)")
            }
            do {
                try LookLibrary.delete(entry)
                print("deleted \(lookID)")
                exit(0)
            } catch {
                fail("删除失败: \(error.localizedDescription)")
            }
        }

        if let index = args.firstIndex(of: "--import-cubes") {
            guard args.count > index + 1 else {
                fail("用法: --import-cubes <folder>")
            }
            let dir = URL(fileURLWithPath: args[index + 1], isDirectory: true)
            let files = (try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
            let cubes = files
                .filter { $0.pathExtension.lowercased() == "cube" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            var count = 0
            for cube in cubes {
                let name = cube.deletingPathExtension().lastPathComponent
                if (try? LookLibrary.importCube(cube, name: name)) != nil {
                    count += 1
                }
            }
            print("imported \(count) looks from \(dir.lastPathComponent)")
            exit(0)
        }

        if let index = args.firstIndex(of: "--import-looks") {
            guard args.count > index + 1 else {
                fail("用法: --import-looks <parent-folder>")
            }
            let dir = URL(fileURLWithPath: args[index + 1], isDirectory: true)
            let subs = (try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )) ?? []
            var count = 0
            for sub in subs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard sub.hasDirectoryPath,
                      FileManager.default.fileExists(atPath: sub.appendingPathComponent("look.json").path) else {
                    continue
                }
                if (try? LookLibrary.importFolder(sub)) != nil {
                    count += 1
                }
            }
            print("imported \(count) look folders from \(dir.lastPathComponent)")
            exit(0)
        }

        if let index = args.firstIndex(of: "--import-look") {
            guard args.count > index + 1 else {
                fail("用法: --import-look <folder>")
            }
            let url = URL(fileURLWithPath: args[index + 1])
            do {
                let entry = try LookLibrary.importFolder(url)
                print("imported \(entry.look.id) \(entry.look.name)")
                exit(0)
            } catch {
                fail("导入失败: \(error.localizedDescription)")
            }
        }

        guard let index = args.firstIndex(of: "--render"),
              args.count > index + 3 else { return }

        let imageURL = URL(fileURLWithPath: args[index + 1])
        let lookID = args[index + 2]
        let outputURL = URL(fileURLWithPath: args[index + 3])

        let looks = LookLibrary.all()
        guard let look = looks.first(where: { $0.id == lookID }) else {
            fail("找不到 Look: \(lookID)\n可用: \(looks.map(\.id).joined(separator: ", "))")
        }

        let engine = RenderEngine()
        print("kernels: vignette=\(KernelLibrary.shared.hasVignette) " +
              "grain=\(KernelLibrary.shared.hasGrain) " +
              "softFocus=\(KernelLibrary.shared.hasSoftFocus) " +
              "aberration=\(KernelLibrary.shared.hasAberration)")

        guard let image = engine.loadImage(url: imageURL) else {
            fail("无法读取图片: \(imageURL.path)")
        }

        var pipeline = PipelineSettings(look: look)
        if let stageText = value("--stage", in: args), let stage = Int(stageText) {
            pipeline.previewStage = stage
        }
        let effectiveLook = pipeline.effectiveLook(base: look)
        let adjustments = pipeline.adjustments()

        var timestamp: TimestampRenderConfig? = nil
        if args.contains("--timestamp") {
            let format: TimestampFormat = value("--timestamp-format", in: args) == "datetime"
                ? .dateTime : .date
            if let text = ImageMetadata.timestampText(for: imageURL, format: format) {
                let style = TimestampStyle.fromCLI(value("--timestamp-style", in: args) ?? "dotmatrix")
                timestamp = TimestampRenderConfig(text: text,
                                                  position: pipeline.timestampPosition,
                                                  style: style,
                                                  colorHex: pipeline.timestampColor,
                                                  opacity: pipeline.timestampOpacity,
                                                  scale: pipeline.timestampScale)
            }
        }

        guard let cgImage = engine.render(image: image,
                                          look: effectiveLook,
                                          adjustments: adjustments,
                                          timestamp: timestamp) else {
            fail("渲染失败")
        }

        let formatName = value("--format", in: args) ?? "png"
        let format: ExportFormat
        switch formatName.lowercased() {
        case "jpg", "jpeg": format = .jpeg
        case "heic": format = .heic
        default: format = .png
        }
        let quality = Double(value("--quality", in: args) ?? "0.9") ?? 0.9

        do {
            try ExportService.write(cgImage: cgImage,
                                    sourceURL: imageURL,
                                    to: outputURL,
                                    options: ExportOptions(format: format, quality: quality))
            print("wrote \(outputURL.path) \(cgImage.width)x\(cgImage.height) \(format.label)")
            exit(0)
        } catch {
            fail("写入失败: \(error)")
        }
    }

    private static func value(_ name: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: name), args.count > index + 1 else { return nil }
        return args[index + 1]
    }

    private static func listLooks() {
        let builtIn = LookLibrary.loadBuiltIn()
        let custom = LookLibrary.loadCustom()
        for look in builtIn {
            print("[built-in] \(look.id)\t\(look.name)")
        }
        for entry in custom {
            print("[custom]   \(entry.look.id)\t\(entry.look.name)")
        }
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(2)
    }
}
