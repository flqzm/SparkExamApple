import SwiftUI
import VisionKit
import UniformTypeIdentifiers

#if os(macOS)
import AppKit

public struct LiveTextImageView: NSViewRepresentable {
    public let image: NSImage
    public let analysis: ImageAnalysis?

    public init(image: NSImage, analysis: ImageAnalysis?) {
        self.image = image
        self.analysis = analysis
    }

    public func makeNSView(context: Context) -> NSImageView {
        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = image

        let overlay = ImageAnalysisOverlayView()
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.preferredInteractionTypes = [.textSelection, .dataDetectors]
        overlay.trackingImageView = imageView
        imageView.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: imageView.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: imageView.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: imageView.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: imageView.bottomAnchor)
        ])
        context.coordinator.overlay = overlay
        return imageView
    }

    public func updateNSView(_ nsView: NSImageView, context: Context) {
        nsView.image = image
        context.coordinator.overlay?.analysis = analysis
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public final class Coordinator {
        var overlay: ImageAnalysisOverlayView?
    }
}

public struct VisionImageScannerView: View {
    public var onInsertTextToNote: ((String) -> Void)?
    public var onInsertImageToPaperKit: ((NSImage) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var selectedImage: NSImage?
    @State private var liveAnalysis: ImageAnalysis?
    @State private var recognizedText: String = ""
    @State private var mathEvalResult: String = ""
    @State private var llmAnalysisResult: String = ""
    @State private var isAnalyzing = false
    @State private var isLlmRunning = false
    @State private var isPickerPresented = false
    @State private var statusHint: String = "导入扫描件、照片或截图，即刻启用 Apple 实况文本与 Vision 离线识别"

    public init(
        onInsertTextToNote: ((String) -> Void)? = nil,
        onInsertImageToPaperKit: ((NSImage) -> Void)? = nil
    ) {
        self.onInsertTextToNote = onInsertTextToNote
        self.onInsertImageToPaperKit = onInsertImageToPaperKit
    }

    public var body: some View {
        let storage = SparkStorage.shared
        VStack(spacing: 16) {
            HStack {
                SparkBadgeIcon(systemName: "text.viewfinder", color: storage.accentColor, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple 原生跨图与手写识别")
                        .font(.title3.bold())
                    Text("Vision 高精度离线 OCR + VisionKit 实况文本划选")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("导入图片") { isPickerPresented = true }
                    .buttonStyle(.borderedProminent)
                Button("粘贴剪贴板") { pasteFromClipboard() }
                    .buttonStyle(.bordered)
                Button("关闭") { dismiss() }
            }

            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.secondary.opacity(0.08))
                    if let img = selectedImage {
                        LiveTextImageView(image: img, analysis: liveAnalysis)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(8)
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "doc.viewfinder")
                                .font(.system(size: 46))
                                .foregroundStyle(.secondary)
                            Text(statusHint)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                    }
                    if isAnalyzing {
                        ProgressView("正在调用 Apple Vision 引擎...")
                            .padding(16)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(alignment: .leading, spacing: 12) {
                    Text("识别文本（可直接编辑）")
                        .font(.headline)

                    TextEditor(text: $recognizedText)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 170)
                        .padding(6)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

                    if !mathEvalResult.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Math Notes 算式验算", systemImage: "function")
                                .font(.caption.bold())
                                .foregroundStyle(storage.accentColor)
                            Text(mathEvalResult)
                                .font(.system(.callout, design: .monospaced))
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(storage.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 10) {
                        Button {
                            runVisionLlmAnalysis()
                        } label: {
                            Label(isLlmRunning ? "大模型解析中..." : "AI 公式与解题解析", systemImage: "sparkles")
                        }
                        .disabled(selectedImage == nil || isLlmRunning)

                        if let img = selectedImage, let onInsertImageToPaperKit {
                            Button {
                                onInsertImageToPaperKit(img)
                                storage.showToast("图片已贴入 PaperKit 原生画布")
                            } label: {
                                Label("贴入画布", systemImage: "photo.badge.plus")
                            }
                        }

                        if !recognizedText.isEmpty, let onInsertTextToNote {
                            Button {
                                let merged = mathEvalResult.isEmpty ? recognizedText : "\(recognizedText)\n\n【算式验算】\n\(mathEvalResult)"
                                onInsertTextToNote(merged)
                                storage.showToast("识别结果已写入笔记")
                                dismiss()
                            } label: {
                                Label("写入笔记", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }

                    if !llmAnalysisResult.isEmpty {
                        Text("AI 视觉解析")
                            .font(.headline)
                        ScrollView {
                            Text(llmAnalysisResult)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 110)
                        .padding(8)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(width: 380)
            }
        }
        .padding(20)
        .frame(minWidth: 880, minHeight: 580)
        .fileImporter(
            isPresented: $isPickerPresented,
            allowedContentTypes: [.image, .png, .jpeg, .heic],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                loadImage(from: url)
            }
        }
    }

    private func loadImage(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let image = NSImage(contentsOf: url) else {
            statusHint = "无法读取所选图片"
            return
        }
        analyze(image: image)
    }

    private func pasteFromClipboard() {
        if let image = NSImage(pasteboard: NSPasteboard.general) {
            analyze(image: image)
        } else {
            statusHint = "剪贴板中没有图片"
        }
    }

    private func analyze(image: NSImage) {
        selectedImage = image
        liveAnalysis = nil
        isAnalyzing = true
        Task {
            do {
                let res = try await AppleVisionService.recognizeText(from: image)
                let live = try? await AppleVisionService.analyzeLiveText(image: image)
                await MainActor.run {
                    self.recognizedText = res.fullText
                    self.mathEvalResult = res.mathEvaluation ?? ""
                    self.liveAnalysis = live
                    self.isAnalyzing = false
                }
            } catch {
                await MainActor.run {
                    self.statusHint = "识别失败：\(error.localizedDescription)"
                    self.isAnalyzing = false
                }
            }
        }
    }

    private func runVisionLlmAnalysis() {
        guard let img = selectedImage,
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let pngData = rep.representation(using: .png, properties: [:]) else { return }
        isLlmRunning = true
        let settings = SparkStorage.shared.aiSettings
        Task {
            let result = await AiGradingService.analyzeImageWithVisionLLM(settings: settings, imageData: pngData)
            await MainActor.run {
                self.isLlmRunning = false
                switch result {
                case .success(let text):
                    self.llmAnalysisResult = text
                case .failure(let err):
                    self.llmAnalysisResult = err.localizedDescription
                }
            }
        }
    }
}

#elseif os(iOS)
import UIKit
import PhotosUI

public struct IOSLiveTextImageView: UIViewRepresentable {
    public let image: UIImage
    public let analysis: ImageAnalysis?

    public init(image: UIImage, analysis: ImageAnalysis?) {
        self.image = image
        self.analysis = analysis
    }

    public func makeUIView(context: Context) -> UIImageView {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.image = image

        let interaction = ImageAnalysisInteraction()
        interaction.preferredInteractionTypes = [.textSelection, .dataDetectors]
        imageView.addInteraction(interaction)
        imageView.isUserInteractionEnabled = true
        context.coordinator.interaction = interaction
        return imageView
    }

    public func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.image = image
        context.coordinator.interaction?.analysis = analysis
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public final class Coordinator {
        var interaction: ImageAnalysisInteraction?
    }
}

public struct VisionImageScannerView: View {
    public var onInsertTextToNote: ((String) -> Void)?
    public var onInsertImageToPaperKit: ((UIImage) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var liveAnalysis: ImageAnalysis?
    @State private var recognizedText: String = ""
    @State private var mathEvalResult: String = ""
    @State private var llmAnalysisResult: String = ""
    @State private var isAnalyzing = false
    @State private var isLlmRunning = false
    @State private var statusHint: String = "从相册选择试卷或错题照片，即刻启用 Apple 实况文本与 Vision 离线识别"

    public init(
        onInsertTextToNote: ((String) -> Void)? = nil,
        onInsertImageToPaperKit: ((UIImage) -> Void)? = nil
    ) {
        self.onInsertTextToNote = onInsertTextToNote
        self.onInsertImageToPaperKit = onInsertImageToPaperKit
    }

    public var body: some View {
        let storage = SparkStorage.shared
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Label("相册选图", systemImage: "photo.on.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            if let img = UIPasteboard.general.image {
                                analyze(image: img)
                            } else {
                                statusHint = "剪贴板中没有图片"
                            }
                        } label: {
                            Label("粘贴图片", systemImage: "doc.on.clipboard")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.secondary.opacity(0.08))
                            .frame(height: 240)
                        if let img = selectedImage {
                            IOSLiveTextImageView(image: img, analysis: liveAnalysis)
                                .frame(height: 230)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .padding(6)
                        } else {
                            VStack(spacing: 8) {
                                Image(systemName: "doc.viewfinder")
                                    .font(.system(size: 36))
                                    .foregroundStyle(.secondary)
                                Text(statusHint)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 16)
                            }
                        }
                        if isAnalyzing {
                            ProgressView("正在识别...")
                                .padding(12)
                                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }

                    Text("识别文本（可直接编辑）")
                        .font(.headline)
                    TextEditor(text: $recognizedText)
                        .font(.system(.callout, design: .monospaced))
                        .frame(minHeight: 140)
                        .padding(6)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))

                    if !mathEvalResult.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Label("Math Notes 算式验算", systemImage: "function")
                                .font(.caption.bold())
                                .foregroundStyle(storage.accentColor)
                            Text(mathEvalResult)
                                .font(.system(.callout, design: .monospaced))
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(storage.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 10) {
                        Button {
                            runVisionLlmAnalysis()
                        } label: {
                            Label(isLlmRunning ? "解析中..." : "AI 解题", systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(selectedImage == nil || isLlmRunning)

                        if let img = selectedImage, let onInsertImageToPaperKit {
                            Button {
                                onInsertImageToPaperKit(img)
                                storage.showToast("已贴入画布")
                            } label: {
                                Label("贴入画布", systemImage: "photo.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    if !recognizedText.isEmpty, let onInsertTextToNote {
                        Button {
                            let merged = mathEvalResult.isEmpty ? recognizedText : "\(recognizedText)\n\n【算式验算】\n\(mathEvalResult)"
                            onInsertTextToNote(merged)
                            storage.showToast("识别结果已写入笔记")
                            dismiss()
                        } label: {
                            Label("写入当前笔记", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if !llmAnalysisResult.isEmpty {
                        Text("AI 视觉解析")
                            .font(.headline)
                        Text(llmAnalysisResult)
                            .font(.callout)
                            .textSelection(.enabled)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
            }
            .navigationTitle("跨图与手写识别")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await MainActor.run { analyze(image: image) }
                    }
                }
            }
        }
    }

    private func analyze(image: UIImage) {
        selectedImage = image
        liveAnalysis = nil
        isAnalyzing = true
        Task {
            do {
                let res = try await AppleVisionService.recognizeText(from: image)
                let live = try? await AppleVisionService.analyzeLiveText(image: image)
                await MainActor.run {
                    self.recognizedText = res.fullText
                    self.mathEvalResult = res.mathEvaluation ?? ""
                    self.liveAnalysis = live
                    self.isAnalyzing = false
                }
            } catch {
                await MainActor.run {
                    self.statusHint = "识别失败：\(error.localizedDescription)"
                    self.isAnalyzing = false
                }
            }
        }
    }

    private func runVisionLlmAnalysis() {
        guard let img = selectedImage, let pngData = img.pngData() else { return }
        isLlmRunning = true
        let settings = SparkStorage.shared.aiSettings
        Task {
            let result = await AiGradingService.analyzeImageWithVisionLLM(settings: settings, imageData: pngData)
            await MainActor.run {
                self.isLlmRunning = false
                switch result {
                case .success(let text):
                    self.llmAnalysisResult = text
                case .failure(let err):
                    self.llmAnalysisResult = err.localizedDescription
                }
            }
        }
    }
}
#endif
