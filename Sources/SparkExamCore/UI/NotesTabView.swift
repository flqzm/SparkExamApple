import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#endif

public struct NotesTabView: View {
    @State private var storage = SparkStorage.shared
    @State private var selectedFilter: NotesFilterTab = .all
    @State private var searchText: String = ""
    @State private var selectedNoteId: String?
    @State private var editorMode: EditorMode = .paperKit
    @State private var showScannerSheet = false
    @State private var showNewNoteAlert = false
    @State private var newNoteTitle = ""
    @State private var newNoteSubject = "数学"
    @State private var canvasBridge: PaperKitCanvasBridge?
    @State private var ocrPreviewText: String = ""
    @State private var isOcrRunning = false
    @State private var jumpSessionQuiz: HtmlQuizItem?
    @State private var jumpQId: String?

    public enum EditorMode: String, CaseIterable, Identifiable {
        case paperKit = "PaperKit 原生手写"
        case text = "文本与错题详情"
        public var id: String { rawValue }
    }

    public init() {}

    public var body: some View {
        #if os(macOS)
        HStack(spacing: 0) {
            sidebarColumn
                .frame(width: 310)
            Divider()
            detailColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if selectedNoteId == nil, let first = filteredNotes.first {
                selectNote(first)
            }
        }
        .sheet(isPresented: $showScannerSheet) {
            scannerSheetContent
        }
        .sheet(isPresented: $showNewNoteAlert) {
            newNoteSheet
        }
        .sheet(item: $jumpSessionQuiz) { quiz in
            ExamHostSessionView(quiz: quiz, initialJumpQId: jumpQId)
        }
        #else
        NavigationStack {
            sidebarColumn
                .navigationTitle("原生记事本")
                .navigationDestination(isPresented: Binding(
                    get: { selectedNoteBinding != nil },
                    set: { active in if !active { selectedNoteId = nil } }
                )) {
                    detailColumn
                        .navigationBarTitleDisplayMode(.inline)
                }
        }
        .sheet(isPresented: $showScannerSheet) {
            scannerSheetContent
        }
        .sheet(isPresented: $showNewNoteAlert) {
            newNoteSheet
        }
        .sheet(item: $jumpSessionQuiz) { quiz in
            ExamHostSessionView(quiz: quiz, initialJumpQId: jumpQId)
        }
        #endif
    }

    @ViewBuilder
    private var scannerSheetContent: some View {
        VisionImageScannerView(
            onInsertTextToNote: { text in
                appendTextToSelectedNote(text)
            },
            onInsertImageToPaperKit: { image in
                canvasBridge?.insertImage(image)
            }
        )
    }

    private var filteredNotes: [NoteItem] {
        storage.notes.filter { item in
            let matchesTab: Bool
            switch selectedFilter {
            case .all: matchesTab = !item.isDeleted
            case .wrongBook: matchesTab = !item.isDeleted && item.sourceType == "WRONG"
            case .starred: matchesTab = !item.isDeleted && item.isStarred
            case .recycleBin: matchesTab = item.isDeleted
            }
            if !matchesTab { return false }
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
            return item.title.localizedCaseInsensitiveContains(searchText)
                || item.content.localizedCaseInsensitiveContains(searchText)
                || item.subject.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var selectedNoteBinding: Binding<NoteItem>? {
        guard let id = selectedNoteId,
              let idx = storage.notes.firstIndex(where: { $0.id == id }) else { return nil }
        return $storage.notes[idx]
    }

    private var sidebarColumn: some View {
        VStack(spacing: 12) {
            HStack {
                SparkBadgeIcon(systemName: "note.text", color: storage.accentColor)
                Text("苹果原生记事本")
                    .font(.headline)
                Spacer()
                Button {
                    newNoteTitle = ""
                    showNewNoteAlert = true
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderedProminent)
            }

            TextField("搜索笔记、错题、学科...", text: $searchText)
                .textFieldStyle(.roundedBorder)

            Picker("分类", selection: $selectedFilter) {
                ForEach(NotesFilterTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            Button {
                showScannerSheet = true
            } label: {
                Label("跨图识字 / 扫描件识别 (VisionKit)", systemImage: "text.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            List(selection: $selectedNoteId) {
                ForEach(filteredNotes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(note.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Spacer()
                            if note.isStarred {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        HStack(spacing: 6) {
                            Text(note.subject)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(storage.accentColor.opacity(0.14), in: Capsule())
                            if note.paperKitFileName != nil {
                                Label("PaperKit", systemImage: "pencil.tip")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(note.dateText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    .tag(note.id)
                    .onTapGesture {
                        selectNote(note)
                    }
                }
            }
            .listStyle(.sidebar)
        }
        .padding(14)
        .padding(.bottom, 74)
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let noteBinding = selectedNoteBinding {
            let note = noteBinding.wrappedValue
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    TextField("笔记标题", text: noteBinding.title)
                        .textFieldStyle(.plain)
                        .font(.title3.bold())
                        .onChange(of: noteBinding.title.wrappedValue) { _, _ in storage.save() }

                    Picker("编辑模式", selection: $editorMode) {
                        ForEach(EditorMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    #if os(macOS)
                    .frame(width: 280)
                    #endif

                    Button {
                        noteBinding.isStarred.wrappedValue.toggle()
                        storage.save()
                    } label: {
                        Image(systemName: note.isStarred ? "star.fill" : "star")
                            .foregroundStyle(note.isStarred ? .yellow : .secondary)
                    }

                    if note.isDeleted {
                        Button("恢复") { storage.restoreFromTrash(note.id) }
                        Button("彻底删除", role: .destructive) {
                            storage.permanentlyDelete(note.id)
                            selectedNoteId = filteredNotes.first?.id
                        }
                    } else {
                        Button(role: .destructive) {
                            storage.moveToTrash(note.id)
                            selectedNoteId = filteredNotes.first?.id
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)

                Divider()

                if editorMode == .paperKit {
                    paperKitEditorArea(note: note, noteBinding: noteBinding)
                } else {
                    textAndWrongDetailArea(note: note, noteBinding: noteBinding)
                }
            }
            .padding(.bottom, 76)
        } else {
            ContentUnavailableView(
                "选择或新建一篇苹果原生笔记",
                systemImage: "pencil.and.scribble",
                description: Text("支持 PaperKit 原生手写绘图、图形插入、Vision 手写文字识别与错题原题回跳。")
            )
            .padding(.bottom, 76)
        }
    }

    @ViewBuilder
    private func paperKitEditorArea(note: NoteItem, noteBinding: Binding<NoteItem>) -> some View {
        if let pkName = note.paperKitFileName {
            let bridge = ensureBridge(for: note.id, fileName: pkName)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("Apple PaperKit 原生画布（手写 / 图形 / 文本框 / 图片）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        runCanvasOCR(bridge: bridge, noteBinding: noteBinding)
                    } label: {
                        Label(isOcrRunning ? "识别中..." : "手写 OCR + Math Notes 验算", systemImage: "text.viewfinder")
                    }
                    .disabled(isOcrRunning)

                    #if os(macOS)
                    Button {
                        exportCanvasPNG(bridge: bridge, title: note.title)
                    } label: {
                        Label("导出 PNG", systemImage: "square.and.arrow.up")
                    }
                    #endif

                    Button {
                        Task {
                            try? await bridge.saveMarkup()
                            storage.showToast("已保存 PaperKit 原生笔记")
                        }
                    } label: {
                        Label("保存画布", systemImage: "checkmark.circle")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.06))

                PaperKitCanvasView(bridge: bridge, isEditable: !note.isDeleted)
                    .id(note.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !ocrPreviewText.isEmpty {
                    Divider()
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("手写识别 & Math Notes 结果")
                                .font(.caption.bold())
                                .foregroundStyle(storage.accentColor)
                            Text(ocrPreviewText)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        Spacer()
                        Button("写入正文") {
                            appendTextToSelectedNote(ocrPreviewText)
                            storage.showToast("识别内容已追加至笔记正文")
                        }
                        .buttonStyle(.bordered)
                        Button("收起") { ocrPreviewText = "" }
                            .buttonStyle(.borderless)
                    }
                    .padding(12)
                    .background(.ultraThinMaterial)
                }
            }
        } else {
            VStack(spacing: 14) {
                Text("当前笔记尚未绑定 PaperKit 手写画布")
                    .font(.headline)
                Button("立即为其开启苹果 PaperKit 原生画布") {
                    let pkName = "\(note.id).paperkit"
                    noteBinding.paperKitFileName.wrappedValue = pkName
                    storage.save()
                    _ = ensureBridge(for: note.id, fileName: pkName)
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func textAndWrongDetailArea(note: NoteItem, noteBinding: Binding<NoteItem>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if note.sourceType == "WRONG" {
                    SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                SparkBadgeIcon(systemName: "exclamationmark.triangle.fill", color: .orange)
                                Text("错题档案 · \(note.chapter ?? note.subject)")
                                    .font(.headline)
                                Spacer()
                                if let qId = note.qId, !qId.isEmpty {
                                    Button("在题库中打开原题") {
                                        openOriginQuestion(subject: note.subject, qId: qId)
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                            if let myAns = note.myAns {
                                Text("我的作答：\(myAns)").foregroundStyle(.red)
                            }
                            if let rightAns = note.rightAns {
                                Text("参考答案：\(rightAns)").foregroundStyle(.green)
                            }
                            if let analysis = note.analysis, !analysis.isEmpty {
                                Text("解析：\(analysis)")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Text("笔记正文")
                    .font(.headline)
                TextEditor(text: noteBinding.content)
                    .font(.body)
                    .frame(minHeight: 320)
                    .padding(8)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    .onChange(of: noteBinding.content.wrappedValue) { _, _ in storage.save() }
            }
            .padding(20)
        }
    }

    private var newNoteSheet: some View {
        VStack(spacing: 16) {
            Text("新建苹果原生笔记")
                .font(.headline)
            TextField("笔记标题", text: $newNoteTitle)
                .textFieldStyle(.roundedBorder)
            Picker("学科", selection: $newNoteSubject) {
                Text("语文").tag("语文")
                Text("数学").tag("数学")
                Text("英语").tag("英语")
                Text("综合").tag("综合")
            }
            .pickerStyle(.segmented)
            HStack {
                Button("取消") { showNewNoteAlert = false }
                Spacer()
                Button("创建") {
                    let title = newNoteTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "\(newNoteSubject) 手写笔记"
                        : newNoteTitle
                    let created = storage.createNote(title: title, subject: newNoteSubject, withPaperKit: true)
                    selectNote(created)
                    showNewNoteAlert = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 360)
    }

    private func selectNote(_ note: NoteItem) {
        if let existingBridge = canvasBridge, existingBridge.hasUnsavedChanges {
            Task { try? await existingBridge.saveMarkup() }
        }
        selectedNoteId = note.id
        ocrPreviewText = ""
        if let pk = note.paperKitFileName {
            canvasBridge = PaperKitCanvasBridge(fileURL: storage.paperKitURL(for: pk))
        } else {
            canvasBridge = nil
        }
    }

    private func ensureBridge(for noteId: String, fileName: String) -> PaperKitCanvasBridge {
        let targetURL = storage.paperKitURL(for: fileName)
        if let current = canvasBridge, current.fileURL == targetURL {
            return current
        }
        let created = PaperKitCanvasBridge(fileURL: targetURL)
        DispatchQueue.main.async {
            self.canvasBridge = created
        }
        return created
    }

    private func appendTextToSelectedNote(_ text: String) {
        guard let id = selectedNoteId,
              let idx = storage.notes.firstIndex(where: { $0.id == id }) else { return }
        if storage.notes[idx].content.isEmpty {
            storage.notes[idx].content = text
        } else {
            storage.notes[idx].content += "\n\n" + text
        }
        storage.save()
    }

    private func runCanvasOCR(bridge: PaperKitCanvasBridge, noteBinding: Binding<NoteItem>) {
        isOcrRunning = true
        Task {
            var parts: [String] = []
            if let indexable = await bridge.extractIndexableContent(), !indexable.isEmpty {
                parts.append("【文本框内容】\n\(indexable)")
            }
            if let cg = await bridge.renderSnapshotCGImage(),
               let res = try? await AppleVisionService.recognizeText(from: cg) {
                if !res.fullText.isEmpty {
                    parts.append("【手写笔迹识别】\n\(res.fullText)")
                }
                if let mathEval = res.mathEvaluation {
                    parts.append("【Math Notes 验算】\n\(mathEval)")
                }
            }
            await MainActor.run {
                self.isOcrRunning = false
                if parts.isEmpty {
                    storage.showToast("画布暂未检测到可识别的手写内容")
                } else {
                    let combined = parts.joined(separator: "\n\n")
                    self.ocrPreviewText = combined
                    noteBinding.ocrExtractedText.wrappedValue = combined
                    storage.save()
                }
            }
        }
    }

    #if os(macOS)
    private func exportCanvasPNG(bridge: PaperKitCanvasBridge, title: String) {
        Task {
            guard let data = await bridge.renderPNGData() else {
                storage.showToast("导出失败：画布渲染为空")
                return
            }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "\(title).png"
            if panel.runModal() == .OK, let url = panel.url {
                try? data.write(to: url)
                storage.showToast("已导出图片至 \(url.lastPathComponent)")
            }
        }
    }
    #endif

    private func openOriginQuestion(subject: String, qId: String) {
        if let quiz = storage.quizzes.first(where: { $0.subject == subject }) ?? storage.quizzes.first {
            jumpQId = qId
            jumpSessionQuiz = quiz
        }
    }
}
