import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

private struct SparkBackupJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

public struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var storage = SparkStorage.shared
    @State private var activeTab = 0 // 0: 外观与语音, 1: AI双通道, 2: 备份与关于
    @State private var channelTab = 0 // 0: 批改通道, 1: 出题通道
    @State private var pingResult: PingTestResult?
    @State private var isTestingPing = false
    @State private var fetchedModels: [String] = []
    @State private var isFetchingModels = false
    @State private var showPricingDialog = false
    @State private var isImportBackupPresented = false
    @State private var isExportBackupPresented = false
    @State private var exportBackupDocument = SparkBackupJSONDocument(data: Data())

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            HStack {
                SparkBadgeIcon(systemName: "slider.horizontal.3", color: storage.accentColor, size: 30)
                Text("控制中心与 AI 引擎配置")
                    .font(.title3.bold())
                Spacer()
                Picker("设置分类", selection: $activeTab) {
                    Text("外观与语音").tag(0)
                    Text("AI 双通道").tag(1)
                    Text("备份与支持").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(width: 300)
                Button("完成") {
                    storage.save()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(18)
            .background(.ultraThinMaterial)
            #else
            VStack(spacing: 10) {
                HStack {
                    SparkBadgeIcon(systemName: "slider.horizontal.3", color: storage.accentColor, size: 28)
                    Text("控制中心")
                        .font(.headline)
                    Spacer()
                    Button("完成") {
                        storage.save()
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
                Picker("设置分类", selection: $activeTab) {
                    Text("外观与语音").tag(0)
                    Text("AI 双通道").tag(1)
                    Text("备份与支持").tag(2)
                }
                .pickerStyle(.segmented)
            }
            .padding(14)
            .background(.ultraThinMaterial)
            #endif

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if activeTab == 0 {
                        appearanceAndSpeechSection
                    } else if activeTab == 1 {
                        aiChannelSection
                    } else {
                        backupAndAboutSection
                    }
                }
                .padding(22)
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, minHeight: 580)
        #endif
        .sheet(isPresented: $showPricingDialog) {
            ModelPricingComparisonSheet()
        }
        .fileExporter(
            isPresented: $isExportBackupPresented,
            document: exportBackupDocument,
            contentType: .json,
            defaultFilename: "SparkExam_Backup_\(SparkDateFormatter.todayString()).json"
        ) { result in
            if case .success = result {
                storage.showToast("备份文件已导出")
            }
        }
        .fileImporter(
            isPresented: $isImportBackupPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    try? storage.importBackupData(data)
                }
            }
        }
    }

    private var appearanceAndSpeechSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SparkBadgeIcon(systemName: "sparkles", color: storage.accentColor)
                        Text("Apple 官方液态玻璃 UI（Liquid Glass）")
                            .font(.headline)
                        Spacer()
                        Toggle("开启液态玻璃", isOn: $storage.liquidGlassEnabled)
                            .onChange(of: storage.liquidGlassEnabled) { _, _ in storage.save() }
                    }
                    Text("使用 Apple macOS 26 / iOS 26 原生 SwiftUI .glassEffect 与 GlassEffectContainer，关闭后自动降级为轻量半透明卡片。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SparkBadgeIcon(systemName: "paintpalette", color: storage.accentColor)
                        Text("主题色板（7 种纯净色系）")
                            .font(.headline)
                    }
                    HStack(spacing: 10) {
                        ForEach(SparkPalettes.all) { palette in
                            let selected = storage.selectedPaletteId == palette.id
                            Button {
                                storage.selectedPaletteId = palette.id
                                storage.save()
                            } label: {
                                Text(palette.name)
                                    .font(.caption.weight(selected ? .bold : .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(selected ? storage.accentColor.opacity(0.22) : Color.secondary.opacity(0.1), in: Capsule())
                                    .overlay(Capsule().strokeBorder(selected ? storage.accentColor : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()

                    HStack {
                        SparkBadgeIcon(systemName: "circle.lefthalf.filled", color: storage.accentColor)
                        Text("深浅外观模式")
                            .font(.headline)
                        Spacer()
                        Picker("外观", selection: Binding(
                            get: { storage.preferDarkMode == nil ? 0 : (storage.preferDarkMode == true ? 2 : 1) },
                            set: { val in
                                storage.preferDarkMode = val == 0 ? nil : (val == 2)
                            }
                        )) {
                            Text("跟随系统").tag(0)
                            Text("浅色").tag(1)
                            Text("深色").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }
                }
            }

            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SparkBadgeIcon(systemName: "waveform", color: storage.accentColor)
                        Text("Apple 原生语音合成 (AVSpeechSynthesizer)")
                            .font(.headline)
                        Spacer()
                        Button("试听测试") {
                            AppleSpeechService.shared.speak(text: "薪火备考已接入苹果原生语音合成引擎，祝你金榜题名！")
                        }
                        .buttonStyle(.bordered)
                    }
                    HStack {
                        Text("朗读语速：\(String(format: "%.1fx", storage.ttsPreferences.speechRate))")
                            .frame(width: 120, alignment: .leading)
                        Slider(value: $storage.ttsPreferences.speechRate, in: 0.6...1.6, step: 0.1)
                            .onChange(of: storage.ttsPreferences.speechRate) { _, _ in storage.save() }
                    }
                    HStack {
                        Text("英语口音")
                        Spacer()
                        Picker("英语口音", selection: $storage.ttsPreferences.englishAccent) {
                            Text("美式英语 (en-US)").tag("en-US")
                            Text("英式英语 (en-GB)").tag("en-GB")
                        }
                        .frame(width: 220)
                    }
                    Toggle("数学符号自动口语化读法", isOn: $storage.ttsPreferences.normalizeMathSymbols)
                        .onChange(of: storage.ttsPreferences.normalizeMathSymbols) { _, _ in storage.save() }
                }
            }
        }
    }

    private var aiChannelSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Picker("通道切换", selection: $channelTab) {
                    Text("通道 A：极速批改").tag(0)
                    Text("通道 B：AI 变式出题").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 320)

                Spacer()

                Button {
                    showPricingDialog = true
                } label: {
                    Label("全平台价格与 1 元可改次数对比", systemImage: "info.circle")
                }
                .buttonStyle(.bordered)
            }

            if channelTab == 1 {
                Toggle("一键复用批改通道的 Base URL 与 API Key", isOn: $storage.aiSettings.reuseGradeConfig)
                    .onChange(of: storage.aiSettings.reuseGradeConfig) { _, _ in storage.save() }
            }

            let activePlatformId = channelTab == 0 ? storage.aiSettings.gradePlatform : storage.aiSettings.generatePlatform
            let currentPreset = PlatformPreset.allPresets.first(where: { $0.id == activePlatformId }) ?? PlatformPreset.allPresets[0]

            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("快捷选择大模型平台")
                        .font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(PlatformPreset.allPresets) { preset in
                                let isSelected = preset.id == activePlatformId
                                Button {
                                    applyPreset(preset)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.name).font(.subheadline.bold())
                                        Text(preset.badge).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? storage.accentColor.opacity(0.2) : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isSelected ? storage.accentColor : .clear, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Text(currentPreset.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if channelTab == 0 || !storage.aiSettings.reuseGradeConfig {
                        TextField(
                            "Base URL",
                            text: channelTab == 0 ? $storage.aiSettings.gradeBaseUrl : $storage.aiSettings.generateBaseUrl
                        )
                        .textFieldStyle(.roundedBorder)

                        SecureField(
                            "API Key (Bearer)",
                            text: channelTab == 0 ? $storage.aiSettings.gradeApiKey : $storage.aiSettings.generateApiKey
                        )
                        .textFieldStyle(.roundedBorder)
                    }

                    HStack {
                        TextField(
                            "模型名称",
                            text: channelTab == 0 ? $storage.aiSettings.gradeModelName : $storage.aiSettings.generateModelName
                        )
                        .textFieldStyle(.roundedBorder)

                        Button(isFetchingModels ? "拉取中..." : "拉取 /models") {
                            fetchModelsList()
                        }
                        .disabled(isFetchingModels)
                    }

                    let activeModel = channelTab == 0 ? storage.aiSettings.gradeModelName : storage.aiSettings.generateModelName
                    let chips = channelTab == 0 ? currentPreset.recommendedGradeModels : currentPreset.recommendedGenerateModels
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(Set(chips + fetchedModels)).sorted(), id: \.self) { m in
                                Button(m) {
                                    if channelTab == 0 { storage.aiSettings.gradeModelName = m }
                                    else { storage.aiSettings.generateModelName = m }
                                    storage.save()
                                }
                                .buttonStyle(.bordered)
                                .tint(m == activeModel ? storage.accentColor : .secondary)
                            }
                        }
                    }

                    if let meta = ModelPricing.findMeta(activeModel) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(meta.platform) · \(meta.modelId)")
                                    .font(.subheadline.bold())
                                Text(meta.badgeText)
                                    .font(.caption.bold())
                                    .foregroundStyle(storage.accentColor)
                            }
                            Text(meta.isFree
                                 ? "免费调用 · 速度：\(meta.speedText) · \(meta.freeNote)"
                                 : "输入 ¥\(meta.inputPerM)/M · 输出 ¥\(meta.outputPerM)/M · 单题约 ¥\(String(format: "%.5f", meta.singleQuestionCost)) · 1 元约可改 \(meta.estimatedQuestionsPerYuan) 次 · 速度 \(meta.speedText)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(storage.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 10) {
                        Button(isTestingPing ? "测速中..." : "连通性极简测速") {
                            runPing()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isTestingPing)

                        if !currentPreset.getKeyUrl.isEmpty, let url = URL(string: currentPreset.getKeyUrl) {
                            Button("获取该平台 API Key") { openURL(url) }
                                .buttonStyle(.bordered)
                        }
                        if let benefitURL = URL(string: "https://platform.qianwenai.com/home/benefits") {
                            Button("千问用尽即停控制台") { openURL(benefitURL) }
                                .buttonStyle(.borderless)
                        }
                    }

                    if let pingResult {
                        Text(pingResult.message)
                            .font(.caption.bold())
                            .foregroundStyle(pingResult.ok ? .green : .red)
                    }
                }
            }
        }
    }

    private var backupAndAboutSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SparkBadgeIcon(systemName: "externaldrive.badge.timemachine", color: storage.accentColor)
                        Text("学习数据 JSON 全量备份与恢复")
                            .font(.headline)
                    }
                    Text("包含科目目标、连胜打卡、错题与文本笔记、AI 双通道设置及 Token 流水（PaperKit 独立手写文件位于 Application Support/SparkExamApple/PaperKitNotes）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        #if os(macOS)
                        Button("导出备份 JSON") { exportBackup() }
                            .buttonStyle(.borderedProminent)
                        #else
                        Button("导出备份 JSON") {
                            if let data = try? storage.exportBackupData() {
                                exportBackupDocument = SparkBackupJSONDocument(data: data)
                                isExportBackupPresented = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        #endif
                        Button("从 JSON 恢复") { isImportBackupPresented = true }
                            .buttonStyle(.bordered)
                    }
                }
            }

            HStack(spacing: 16) {
                qrCard(title: "联系作者交流", imageName: "contact_qrcode.png")
                qrCard(title: "赞赏支持开发", imageName: "alipay_donation_qrcode.png")
            }
        }
    }

    private func qrCard(title: String, imageName: String) -> some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(spacing: 10) {
                Text(title).font(.headline)
                #if os(macOS)
                if let url = ResourceLocator.url(forResource: imageName),
                   let img = NSImage(contentsOf: url) {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 160, height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("未找到二维码图片").font(.caption).foregroundStyle(.secondary)
                }
                #elseif os(iOS)
                if let url = ResourceLocator.url(forResource: imageName),
                   let img = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    Text("未找到二维码图片").font(.caption).foregroundStyle(.secondary)
                }
                #endif
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func applyPreset(_ preset: PlatformPreset) {
        if channelTab == 0 {
            storage.aiSettings.gradePlatform = preset.id
            storage.aiSettings.gradeBaseUrl = preset.baseUrl
            storage.aiSettings.gradeModelName = preset.defaultGradeModel
        } else {
            storage.aiSettings.generatePlatform = preset.id
            storage.aiSettings.generateBaseUrl = preset.baseUrl
            storage.aiSettings.generateModelName = preset.defaultGenerateModel
        }
        storage.save()
    }

    private func fetchModelsList() {
        let baseUrl = channelTab == 0 ? storage.aiSettings.gradeBaseUrl : storage.aiSettings.effectiveGenerateBaseUrl
        let key = channelTab == 0 ? storage.aiSettings.gradeApiKey : storage.aiSettings.effectiveGenerateApiKey
        isFetchingModels = true
        Task {
            let models = await AiGradingService.fetchModels(baseUrl: baseUrl, apiKey: key)
            await MainActor.run {
                self.fetchedModels = models
                self.isFetchingModels = false
                if models.isEmpty { storage.showToast("未拉取到模型列表，请检查 Key 或 Base URL") }
            }
        }
    }

    private func runPing() {
        let baseUrl = channelTab == 0 ? storage.aiSettings.gradeBaseUrl : storage.aiSettings.effectiveGenerateBaseUrl
        let key = channelTab == 0 ? storage.aiSettings.gradeApiKey : storage.aiSettings.effectiveGenerateApiKey
        let model = channelTab == 0 ? storage.aiSettings.gradeModelName : storage.aiSettings.generateModelName
        isTestingPing = true
        Task {
            let res = await AiGradingService.runPingTest(baseUrl: baseUrl, apiKey: key, model: model)
            await MainActor.run {
                self.pingResult = res
                self.isTestingPing = false
            }
        }
    }

    #if os(macOS)
    private func exportBackup() {
        guard let data = try? storage.exportBackupData() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "SparkExam_Backup_\(SparkDateFormatter.todayString()).json"
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
            storage.showToast("备份已保存至 \(url.lastPathComponent)")
        }
    }
    #endif
}

private struct ModelPricingComparisonSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("全平台模型价格与 1 元可改次数对比表")
                    .font(.title3.bold())
                Spacer()
                Button("关闭") { dismiss() }
            }
            List(ModelPricing.allPresets) { meta in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(meta.platform) · \(meta.modelId)").font(.headline)
                        Text(meta.badgeText).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(meta.isFree ? "免费" : "¥\(meta.inputPerM) / ¥\(meta.outputPerM)")
                        .font(.caption.monospacedDigit())
                        .frame(width: 110, alignment: .trailing)
                    Text(meta.speedText)
                        .font(.caption)
                        .frame(width: 100, alignment: .trailing)
                    Text(meta.isFree ? "免费体验" : "约 \(meta.estimatedQuestionsPerYuan) 次/元")
                        .font(.subheadline.bold().monospacedDigit())
                        .frame(width: 110, alignment: .trailing)
                }
                .padding(.vertical, 4)
            }
            Text("按单题平均 500 输入 + 180 输出 Tokens 估算，实际扣费以平台官方账单为准。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        #if os(macOS)
        .frame(minWidth: 680, minHeight: 460)
        #endif
    }
}
