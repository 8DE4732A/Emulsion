import AppKit
import Combine
import CoreGraphics
import CoreImage
import Foundation

final class EditorModel: ObservableObject {
    @Published var looks: [LookDefinition] = []
    @Published var selectedLookID: String = ""
    @Published var preview: CGImage?
    @Published var originalPreview: CGImage?
    @Published var status: String = "打开一张照片开始"
    @Published var isRendering: Bool = false
    @Published var renderTime: Double = 0

    @Published var pipeline = PipelineSettings()
    @Published var exportFormat: ExportFormat = .png
    @Published var exportQuality: Double = 0.9

    private let engine = RenderEngine()
    private let renderQueue = DispatchQueue(label: "app.emulsion.render", qos: .userInitiated)
    private var imageURL: URL?
    private var sourceImage: CIImage?
    private var renderGeneration = 0
    private var pendingWork: DispatchWorkItem?
    private var customEntries: [String: LookEntry] = [:]

    var currentLook: LookDefinition? {
        looks.first { $0.id == selectedLookID }
    }

    var currentFrameVariantCount: Int {
        guard let assets = currentLook?.frame?.assets, !assets.isEmpty else { return 1 }
        return max(1, assets.values.map(\.count).max() ?? 1)
    }

    func resetPipeline() {
        guard let look = currentLook else { return }
        pipeline = PipelineSettings(look: look)
        scheduleRender(immediate: true)
    }

    func cycleFrameVariant() {
        let count = currentFrameVariantCount
        guard count > 1 else { return }
        pipeline.frameVariant = (pipeline.frameVariant + 1) % count
        scheduleRender()
    }

    init() {
        reloadLooks()
    }

    func reloadLooks(preferredID: String? = nil) {
        let builtIn = LookLibrary.loadBuiltIn()
        let custom = LookLibrary.loadCustom()
        customEntries = Dictionary(uniqueKeysWithValues: custom.map { ($0.look.id, $0) })
        looks = builtIn + custom.map { $0.look }

        guard !looks.isEmpty else {
            status = "找不到 Look 资源"
            return
        }
        let targetID = preferredID ?? selectedLookID
        if let look = looks.first(where: { $0.id == targetID }) {
            select(look)
        } else if let first = looks.first {
            select(first)
        }
    }

    func isCustom(_ look: LookDefinition) -> Bool {
        customEntries[look.id] != nil
    }

    func importCube(url: URL, name: String? = nil) {
        do {
            let entry = try LookLibrary.importCube(url, name: name)
            reloadLooks(preferredID: entry.look.id)
            status = "已导入 \(entry.look.name)"
        } catch {
            status = "导入失败：\(error.localizedDescription)"
        }
    }

    func importFolder(url: URL) {
        do {
            let entry = try LookLibrary.importFolder(url)
            reloadLooks(preferredID: entry.look.id)
            status = "已导入 \(entry.look.name)"
        } catch {
            status = "导入失败：\(error.localizedDescription)"
        }
    }

    func delete(_ look: LookDefinition) {
        guard let entry = customEntries[look.id] else { return }
        do {
            let wasSelected = selectedLookID == look.id
            try LookLibrary.delete(entry)
            reloadLooks(preferredID: wasSelected ? nil : selectedLookID)
            status = "已删除 \(look.name)"
        } catch {
            status = "删除失败：\(error.localizedDescription)"
        }
    }

    func select(_ look: LookDefinition) {
        selectedLookID = look.id
        pipeline = PipelineSettings(look: look)
        scheduleRender(immediate: true)
    }

    func open(_ url: URL) {
        imageURL = url
        sourceImage = engine.loadImage(url: url)
        status = url.lastPathComponent
        scheduleRender(immediate: true)
    }

    func scheduleRender(immediate: Bool = false) {
        pendingWork?.cancel()
        guard let url = imageURL, let effectiveLook else { return }

        renderGeneration += 1
        let generation = renderGeneration
        let adjustments = pipeline.adjustments()
        let timestampSettings = pipeline
        let source = sourceImage
        isRendering = true
        status = "渲染中…"

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard let image = source ?? self.engine.loadImage(url: url) else {
                DispatchQueue.main.async {
                    guard generation == self.renderGeneration else { return }
                    self.isRendering = false
                    self.status = "无法读取图片"
                }
                return
            }

            let timestamp = self.timestampConfig(for: url, pipeline: timestampSettings)
            let start = CFAbsoluteTimeGetCurrent()
            let cg = self.engine.render(image: image,
                                        look: effectiveLook,
                                        adjustments: adjustments,
                                        timestamp: timestamp,
                                        maxDimension: 2048)
            let original = self.engine.renderOriginal(image: image,
                                                      look: effectiveLook,
                                                      adjustments: adjustments,
                                                      maxDimension: 2048)
            let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000

            DispatchQueue.main.async {
                guard generation == self.renderGeneration else { return }
                self.isRendering = false
                if let cg {
                    self.preview = cg
                    self.originalPreview = original
                    self.renderTime = elapsed
                    self.status = "\(url.lastPathComponent) · \(cg.width) × \(cg.height)"
                } else {
                    self.status = "渲染失败"
                }
            }
        }

        pendingWork = work
        if immediate {
            renderQueue.async(execute: work)
        } else {
            renderQueue.asyncAfter(deadline: .now() + 0.10, execute: work)
        }
    }

    private var effectiveLook: LookDefinition? {
        guard let look = currentLook else { return nil }
        return pipeline.effectiveLook(base: look)
    }

    private func timestampConfig(for url: URL, pipeline: PipelineSettings) -> TimestampRenderConfig? {
        guard pipeline.timestampEnabled,
              let text = ImageMetadata.timestampText(for: url, format: pipeline.timestampFormat) else {
            return nil
        }
        return TimestampRenderConfig(text: text,
                                     position: pipeline.timestampPosition,
                                     style: pipeline.timestampStyle,
                                     colorHex: pipeline.timestampColor,
                                     opacity: pipeline.timestampOpacity,
                                     scale: pipeline.timestampScale)
    }

    func export(to url: URL) throws {
        guard let imageURL, currentLook != nil else {
            throw NSError(domain: "Emulsion", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "没有可导出的图片"])
        }
        guard let image = sourceImage ?? engine.loadImage(url: imageURL) else {
            throw NSError(domain: "Emulsion", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "无法读取图片"])
        }

        let adjustments = pipeline.adjustments()
        let timestamp = timestampConfig(for: imageURL, pipeline: pipeline)
        guard let effective = effectiveLook,
              let cg = engine.render(image: image,
                                     look: effective,
                                     adjustments: adjustments,
                                     timestamp: timestamp) else {
            throw NSError(domain: "Emulsion", code: 3,
                          userInfo: [NSLocalizedDescriptionKey: "渲染失败"])
        }

        try ExportService.write(cgImage: cg,
                                sourceURL: imageURL,
                                to: url,
                                options: ExportOptions(format: exportFormat, quality: exportQuality))
        status = "已导出 \(url.lastPathComponent)"
    }

    func batchExport(urls: [URL], to directory: URL) {
        guard let effective = effectiveLook, !urls.isEmpty else { return }
        let adjustments = pipeline.adjustments()
        let timestampSettings = pipeline
        let options = ExportOptions(format: exportFormat, quality: exportQuality)

        isRendering = true
        status = "批量导出 0/\(urls.count)"

        renderQueue.async { [weak self] in
            guard let self else { return }
            var success = 0
            var failed = 0

            for (index, url) in urls.enumerated() {
                let timestamp = self.timestampConfig(for: url, pipeline: timestampSettings)
                guard let image = self.engine.loadImage(url: url),
                      let cg = self.engine.render(image: image,
                                                  look: effective,
                                                  adjustments: adjustments,
                                                  timestamp: timestamp) else {
                    failed += 1
                    continue
                }

                let base = url.deletingPathExtension().lastPathComponent
                var output = directory
                    .appendingPathComponent(base)
                    .appendingPathExtension(options.format.fileExtension)
                var counter = 1
                while FileManager.default.fileExists(atPath: output.path) {
                    output = directory
                        .appendingPathComponent("\(base)-\(counter)")
                        .appendingPathExtension(options.format.fileExtension)
                    counter += 1
                }

                do {
                    try ExportService.write(cgImage: cg,
                                            sourceURL: url,
                                            to: output,
                                            options: options)
                    success += 1
                } catch {
                    failed += 1
                }

                let done = index + 1
                DispatchQueue.main.async {
                    self.status = "批量导出 \(done)/\(urls.count)"
                }
            }

            DispatchQueue.main.async {
                self.isRendering = false
                self.status = "批量完成：成功 \(success)，失败 \(failed)"
            }
        }
    }
}
