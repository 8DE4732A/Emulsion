import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct EditorView: View {
    @StateObject private var model = EditorModel()
    @State private var showImporter = false
    @State private var searchText = ""
    @State private var showCompare = false
    @State private var split: CGFloat = 0.5
    @State private var proMode = false

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            previewArea
            Divider()
            inspector
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                model.open(url)
            case .failure(let error):
                model.status = "打开失败：\(error.localizedDescription)"
            }
        }
        .onChange(of: model.pipeline) { _ in model.scheduleRender() }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Menu {
                    Button("导入 .cube…") { importCube() }
                    Button("导入 Look 文件夹…") { importFolder() }
                } label: {
                    Label("导入 Look", systemImage: "square.and.arrow.down")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("打开图片", systemImage: "folder")
                }
                Button {
                    showCompare.toggle()
                } label: {
                    Label("对比", systemImage: "rectangle.split.2x1")
                }
                .disabled(model.originalPreview == nil || model.preview == nil)

                Button {
                    exportImage()
                } label: {
                    Label("导出", systemImage: "square.and.arrow.up")
                }
                .disabled(model.preview == nil)
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("LOOKS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)
                Text("胶片风格预设")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

            TextField("搜索 Look", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                .padding(.horizontal, 10)
                .padding(.bottom, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    Text("内置")
                        .font(.system(size: 9.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)

                    ForEach(builtInLooks) { look in
                        LookRow(look: look,
                                selected: look.id == model.selectedLookID,
                                isCustom: false) {
                            model.select(look)
                        }
                    }

                    if !customLooks.isEmpty {
                        Text("导入")
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(1.2)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)

                        ForEach(customLooks) { look in
                            LookRow(look: look,
                                    selected: look.id == model.selectedLookID,
                                    isCustom: true) {
                                model.select(look)
                            }
                            .contextMenu {
                                Button("删除 Look", role: .destructive) {
                                    confirmDelete(look)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 0)
        }
        .frame(width: 232)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: - Preview

    private var previewArea: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)

            if showCompare, let processed = model.preview, let original = model.originalPreview {
                GeometryReader { geo in
                    ZStack {
                        Image(decorative: original, scale: 1)
                            .resizable()
                            .scaledToFit()
                        Image(decorative: processed, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .mask(alignment: .leading) {
                                Rectangle()
                                    .frame(width: max(0, min(geo.size.width, geo.size.width * split)))
                            }
                        ZStack {
                            Rectangle()
                                .fill(Color.white.opacity(0.9))
                                .frame(width: 1.5)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 18, height: 18)
                                .overlay(
                                    Image(systemName: "arrow.left.and.right")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.black.opacity(0.65))
                                )
                                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        }
                        .position(x: geo.size.width * split, y: geo.size.height / 2)
                        Text("原图  ↔  效果")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.35), in: Capsule())
                            .position(x: geo.size.width / 2, y: 22)
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                split = max(0.02, min(0.98, value.location.x / max(geo.size.width, 1)))
                            }
                    )
                }
                .padding(24)
            } else if let preview = model.preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(24)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(model.status)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Button("打开图片") { showImporter = true }
                        .buttonStyle(.borderedProminent)
                }
            }

            if model.isRendering {
                ProgressView()
                    .controlSize(.small)
                    .padding(8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
    }

    // MARK: - Inspector

    private var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let look = model.currentLook {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(look.name)
                            .font(.system(size: 15, weight: .semibold))
                        Text(look.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("模式", selection: $proMode) {
                    Text("简单").tag(false)
                    Text("专业").tag(true)
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 6) {
                    Text("画幅比例").font(.system(size: 11.5))
                    Picker("画幅比例", selection: $model.pipeline.ratio) {
                        ForEach(AspectRatio.allCases) { ratio in
                            Text(ratio.label).tag(ratio)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                if proMode {
                    professionalPipeline
                } else {
                    simpleControls
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("导出格式").font(.system(size: 11.5))
                    Picker("导出格式", selection: $model.exportFormat) {
                        ForEach(ExportFormat.allCases) { format in
                            Text(format.label).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                if model.exportFormat != .png {
                    param("质量", value: $model.exportQuality, range: 0.5...1, format: "%.0f%%", percent: true)
                }

                HStack {
                    Button("导出…") { exportImage() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.preview == nil)
                    Button("批量导出…") { batchExport() }
                        .buttonStyle(.bordered)
                        .disabled(model.preview == nil)
                }

                if let look = model.currentLook, model.isCustom(look) {
                    Button("删除此 Look", role: .destructive) {
                        confirmDelete(look)
                    }
                    .buttonStyle(.bordered)
                }

                Divider()

                Text(model.status)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text(String(format: "预览渲染 %.0f ms", model.renderTime))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
        }
        .frame(width: 324)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private var simpleControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            param("Look 强度", value: $model.pipeline.lutStrength, range: 0...1, format: "%.0f%%", percent: true)
            param("颗粒", value: $model.pipeline.grainStrength, range: 0...1, format: "%.0f%%", percent: true)
            param("暗角", value: $model.pipeline.vignetteStrength, range: 0...1, format: "%.0f%%", percent: true)
            param("柔焦", value: $model.pipeline.softFocusStrength, range: 0...1, format: "%.0f%%", percent: true)
            param("色差", value: $model.pipeline.aberrationStrength, range: 0...1, format: "%.0f%%", percent: true)
            param("漏光叠加", value: $model.pipeline.overlayStrength, range: 0...1, format: "%.0f%%", percent: true)

            Toggle("照片边框", isOn: $model.pipeline.frameEnabled)
                .toggleStyle(.switch)
            Toggle("时间水印", isOn: $model.pipeline.timestampEnabled)
                .toggleStyle(.switch)
            if model.pipeline.timestampEnabled {
                param("水印大小", value: $model.pipeline.timestampScale, range: 0.3...2.0)
            }

            frameVariantButton

            resetButton
        }
    }

    private var professionalPipeline: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("预览步骤").font(.system(size: 11.5))
                Spacer()
                Picker("预览步骤", selection: $model.pipeline.previewStage) {
                    Text("完整").tag(-1)
                    Text("1 LUT").tag(0)
                    Text("2 柔焦").tag(1)
                    Text("3 色差").tag(2)
                    Text("4 暗角").tag(3)
                    Text("5 漏光").tag(4)
                    Text("6 颗粒").tag(5)
                    Text("7 时间水印").tag(6)
                    Text("8 边框").tag(7)
                }
                .labelsHidden()
                .frame(width: 120)
            }

            stageHeader(0, "LUT 调色", enabled: $model.pipeline.lutEnabled)
            if model.pipeline.lutEnabled {
                param("Intensity", value: $model.pipeline.lutIntensity, range: 0...1)
                param("整体强度", value: $model.pipeline.lutStrength, range: 0...1, format: "%.0f%%", percent: true)
            }

            stageHeader(1, "柔焦", enabled: $model.pipeline.softFocusEnabled)
            if model.pipeline.softFocusEnabled {
                param("强度", value: $model.pipeline.softFocusStrength, range: 0...1, format: "%.0f%%", percent: true)
                param("WidthOffset", value: $model.pipeline.softFocusWidthOffset, range: 0...10)
                param("HeightOffset", value: $model.pipeline.softFocusHeightOffset, range: 0...10)
                param("ColorMultiplier", value: $model.pipeline.softFocusColorMultiplier, range: 0.5...1)
                param("MaskRadius", value: $model.pipeline.softFocusMaskRadius, range: 0...1)
            }

            stageHeader(2, "色差", enabled: $model.pipeline.aberrationEnabled)
            if model.pipeline.aberrationEnabled {
                param("强度", value: $model.pipeline.aberrationStrength, range: 0...1, format: "%.0f%%", percent: true)
                param("Blur", value: $model.pipeline.aberrationBlur, range: 0...0.1, format: "%.4f")
                param("Falloff", value: $model.pipeline.aberrationFalloff, range: 0...10)
            }

            stageHeader(3, "暗角", enabled: $model.pipeline.vignetteEnabled)
            if model.pipeline.vignetteEnabled {
                param("强度", value: $model.pipeline.vignetteStrength, range: 0...1, format: "%.0f%%", percent: true)
                param("Alpha", value: $model.pipeline.vignetteAlpha, range: 0...1)
                param("Start", value: $model.pipeline.vignetteStart, range: 0...1)
                param("End", value: $model.pipeline.vignetteEnd, range: 0...1)
            }

            stageHeader(4, "漏光叠加", enabled: $model.pipeline.overlayEnabled)
            if model.pipeline.overlayEnabled {
                param("强度", value: $model.pipeline.overlayStrength, range: 0...1, format: "%.0f%%", percent: true)
                param("Opacity", value: $model.pipeline.overlayOpacity, range: 0...1)
                labeledPicker("混合模式",
                              selection: $model.pipeline.overlayBlend,
                              options: OverlayBlend.allCases.map { (label: $0.rawValue, value: $0.rawValue) })
                if let file = model.pipeline.overlayFile {
                    Text(file).font(.system(size: 9.5)).foregroundStyle(.tertiary).lineLimit(1)
                }
            }

            stageHeader(5, "颗粒", enabled: $model.pipeline.grainEnabled)
            if model.pipeline.grainEnabled {
                param("强度", value: $model.pipeline.grainStrength, range: 0...1, format: "%.0f%%", percent: true)
                param("Amount", value: $model.pipeline.grainAmount, range: 0...1)
                param("GrainSize", value: $model.pipeline.grainSize, range: 0...100, format: "%.0f")
            }

            stageHeader(6, "时间水印", enabled: $model.pipeline.timestampEnabled)
            if model.pipeline.timestampEnabled {
                labeledPicker("样式",
                              selection: $model.pipeline.timestampStyle,
                              options: TimestampStyle.allCases.map { (label: $0.label, value: $0) })
                labeledPicker("格式",
                              selection: $model.pipeline.timestampFormat,
                              options: TimestampFormat.allCases.map { (label: $0.label, value: $0) })
                labeledPicker("位置",
                              selection: $model.pipeline.timestampPosition,
                              options: TimestampPosition.allCases.map { (label: $0.label, value: $0) })
                labeledPicker("颜色",
                              selection: $model.pipeline.timestampColor,
                              options: [("橙", "#FF8A3D"), ("白", "#FFFFFF"), ("红", "#FF5A4E")]
                                .map { (label: $0.0, value: $0.1) })
                param("大小", value: $model.pipeline.timestampScale, range: 0.3...2.0)
                param("透明度", value: $model.pipeline.timestampOpacity, range: 0.2...1, format: "%.0f%%", percent: true)
                Text("示例：26 12 30")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            }

            stageHeader(7, "边框", enabled: $model.pipeline.frameEnabled)
            if model.pipeline.frameEnabled {
                frameVariantButton
                if let frame = model.currentLook?.frame {
                    Text(frame.frameMode == .asset ? "素材边框" : "程序化纸张边框")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }

            resetButton
        }
    }

    @ViewBuilder
    private var frameVariantButton: some View {
        if model.currentFrameVariantCount > 1 {
            Button("换边框 \(model.pipeline.frameVariant + 1)/\(model.currentFrameVariantCount)") {
                model.cycleFrameVariant()
            }
            .buttonStyle(.bordered)
        }
    }

    private var resetButton: some View {
        Button("重置为预设") { model.resetPipeline() }
            .buttonStyle(.bordered)
    }

    private func stageHeader(_ index: Int, _ title: String, enabled: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Text("\(index + 1)")
                .font(.system(size: 9.5, weight: .bold))
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color.accentColor.opacity(0.18)))
            Text(title)
                .font(.system(size: 12, weight: .semibold))
            Spacer()
            Toggle("", isOn: enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.top, 4)
    }

    private func param(_ title: String,
                       value: Binding<Double>,
                       range: ClosedRange<Double>,
                       format: String = "%.2f",
                       percent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.system(size: 10.5)).foregroundStyle(.secondary)
                Spacer()
                Text(String(format: format, percent ? value.wrappedValue * 100 : value.wrappedValue))
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            Slider(value: value, in: range)
                .controlSize(.small)
        }
    }

    private func labeledPicker<Value: Hashable>(_ title: String,
                                                selection: Binding<Value>,
                                                options: [(label: String, value: Value)]) -> some View {
        HStack {
            Text(title).font(.system(size: 10.5)).foregroundStyle(.secondary)
            Spacer()
            Picker("", selection: selection) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                    Text(option.label).tag(option.value)
                }
            }
            .labelsHidden()
            .frame(width: 110)
        }
    }

    private var builtInLooks: [LookDefinition] {
        filter(model.looks.filter { !model.isCustom($0) })
    }

    private var customLooks: [LookDefinition] {
        filter(model.looks.filter { model.isCustom($0) })
    }

    private func filter(_ looks: [LookDefinition]) -> [LookDefinition] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return looks }
        return looks.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            $0.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    private func importCube() {
        let urls = chooseFiles(allowedContentTypes: [UTType(filenameExtension: "cube") ?? .data])
        for url in urls {
            model.importCube(url: url)
        }
    }

    private func importFolder() {
        guard let url = chooseDirectory() else { return }
        model.importFolder(url: url)
    }

    private func chooseFiles(allowedContentTypes: [UTType]) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = allowedContentTypes
        guard panel.runModal() == .OK else { return [] }
        return panel.urls
    }

    private func chooseDirectory(prompt: String? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if let prompt { panel.prompt = prompt }
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    private func confirmDelete(_ look: LookDefinition) {
        let alert = NSAlert()
        alert.messageText = "删除这个 Look？"
        alert.informativeText = look.name + "\n该操作会删除已导入的 LUT 与资源。"
        alert.addButton(withTitle: "删除")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            model.delete(look)
        }
    }

    private func exportImage() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [model.exportFormat.utType]
        panel.nameFieldStringValue = "Emulsion.\(model.exportFormat.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.export(to: url)
        } catch {
            model.status = "导出失败：\(error.localizedDescription)"
        }
    }

    private func batchExport() {
        let urls = chooseFiles(allowedContentTypes: [.image])
        guard !urls.isEmpty, let folder = chooseDirectory(prompt: "选择输出文件夹") else { return }
        model.batchExport(urls: urls, to: folder)
    }
}

private struct LookRow: View {
    let look: LookDefinition
    let selected: Bool
    let isCustom: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(hex: look.swatch.first ?? "#888888"),
                                Color(hex: look.swatch.last ?? "#333333")
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 36, height: 36)
                    .overlay(
                        RoundedRectangle(cornerRadius: 9)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(look.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(look.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                if isCustom {
                    Text("CUSTOM")
                        .font(.system(size: 7.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(selected ? Color.accentColor.opacity(0.16) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
