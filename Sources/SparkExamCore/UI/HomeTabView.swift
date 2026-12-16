import SwiftUI
import UniformTypeIdentifiers

public struct HomeTabView: View {
    @State private var storage = SparkStorage.shared
    @State private var activeQuiz: HtmlQuizItem?
    @State private var pendingJumpQId: String?
    @State private var isImportPresented = false
    @State private var isEditingCountdown = false
    @State private var editExamName = ""
    @State private var editExamDate = Date()
    @State private var editingSubject: SubjectScore?
    @State private var editCurrentScore = ""
    @State private var editTargetScore = ""
    @State private var now = Date()

    public var onNavigateToNotes: () -> Void

    public init(onNavigateToNotes: @escaping () -> Void) {
        self.onNavigateToNotes = onNavigateToNotes
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                clockHeaderBanner
                quizBookshelfSection
                metricsGridSection
                subjectsProgressSection
                recentNotesSection
            }
            .padding(24)
            .padding(.bottom, 86)
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                now = Date()
            }
        }
        .fileImporter(
            isPresented: $isImportPresented,
            allowedContentTypes: [.html],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                storage.importCustomHtmlQuiz(from: url, subject: "自选")
            }
        }
        .sheet(item: $activeQuiz) { quiz in
            ExamHostSessionView(
                quiz: quiz,
                initialJumpQId: pendingJumpQId
            )
            .onDisappear { pendingJumpQId = nil }
        }
        .sheet(isPresented: $isEditingCountdown) {
            countdownEditorSheet
        }
        .sheet(item: $editingSubject) { subject in
            subjectEditorSheet(subject)
        }
    }

    private var clockHeaderBanner: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            HStack(spacing: 14) {
                SparkBadgeIcon(systemName: "clock.fill", color: storage.accentColor, size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(now.formatted(date: .complete, time: .shortened))
                        .font(.headline)
                    Text("薪火备考 · Apple 原生版（SwiftUI Liquid Glass + PaperKit + Vision）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                SparkGlassActionButton(
                    storage.streak.checkedInDates.contains(SparkDateFormatter.todayString()) ? "今日已打卡" : "立即打卡",
                    systemImage: storage.streak.checkedInDates.contains(SparkDateFormatter.todayString()) ? "checkmark.circle.fill" : "flame",
                    tint: storage.accentColor,
                    isGlassEnabled: storage.liquidGlassEnabled
                ) {
                    storage.checkInToday()
                    storage.showToast("已完成今日备考打卡")
                }
            }
        }
    }

    private var quizBookshelfSection: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SparkBadgeIcon(systemName: "books.vertical.fill", color: storage.accentColor)
                    Text("全真题库与模考书架")
                        .font(.title3.bold())
                    Spacer()
                    Button {
                        isImportPresented = true
                    } label: {
                        Label("导入 HTML 试卷", systemImage: "plus.circle")
                    }
                    .buttonStyle(.bordered)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(storage.quizzes) { quiz in
                        Button {
                            activeQuiz = quiz
                        } label: {
                            HStack(spacing: 12) {
                                SparkBadgeIcon(
                                    systemName: iconForSubject(quiz.subject),
                                    color: colorForSubject(quiz.subject),
                                    size: 38
                                )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(quiz.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(quiz.subject) · 点击进入 WebKit 原生刷题")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var metricsGridSection: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) {
            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        SparkBadgeIcon(systemName: "flame.fill", color: .orange)
                        Text("连胜记录")
                            .font(.headline)
                    }
                    Text("\(storage.streak.streakDays) 天")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text("已坚持 \(storage.streak.completedWeeks) 周 · 累计打卡 \(storage.streak.checkedInDates.count) 天")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        SparkBadgeIcon(systemName: "timer", color: storage.accentColor)
                        Text("距 \(storage.streak.examName)")
                            .font(.headline)
                        Spacer()
                        Button("修改") {
                            editExamName = storage.streak.examName
                            isEditingCountdown = true
                        }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    }
                    Text("\(storage.streak.daysRemaining) 天")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(storage.accentColor)
                    Text("目标日期：\(storage.streak.examDate)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var subjectsProgressSection: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SparkBadgeIcon(systemName: "target", color: storage.accentColor)
                    Text("考纲成绩与目标差距大盘")
                        .font(.title3.bold())
                    Spacer()
                    Text("交卷后自动同步")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(storage.subjects) { subj in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(subj.name)
                                .font(.headline)
                            Spacer()
                            Text("\(Int(subj.currentScore)) / \(Int(subj.targetScore)) 分")
                                .font(.subheadline.monospacedDigit().bold())
                            Button("调整") {
                                editingSubject = subj
                                editCurrentScore = "\(Int(subj.currentScore))"
                                editTargetScore = "\(Int(subj.targetScore))"
                            }
                            .buttonStyle(.borderless)
                            .font(.caption)
                        }
                        ProgressView(value: subj.progress)
                            .tint(colorForSubject(subj.name))
                        if !subj.remarks.isEmpty {
                            Text(subj.remarks)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var recentNotesSection: some View {
        let activeNotes = storage.notes.filter { !$0.isDeleted }
        return SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SparkBadgeIcon(systemName: "note.text", color: storage.accentColor)
                    Text("重点备考笔记速览")
                        .font(.title3.bold())
                    Spacer()
                    Button("进入苹果原生记事本") {
                        onNavigateToNotes()
                    }
                    .buttonStyle(.bordered)
                }

                if activeNotes.isEmpty {
                    Text("暂无笔记，可在错题本或苹果原生 PaperKit 记事本中新建。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(activeNotes.prefix(4)) { note in
                        HStack(spacing: 10) {
                            SparkBadgeIcon(
                                systemName: note.sourceType == "WRONG" ? "exclamationmark.triangle" : "pencil.tip",
                                color: note.sourceType == "WRONG" ? .orange : storage.accentColor,
                                size: 24
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(note.title)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text("\(note.subject) · \(note.dateText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if note.isStarred {
                                Image(systemName: "star.fill")
                                    .foregroundStyle(.yellow)
                            }
                        }
                    }
                }
            }
        }
    }

    private var countdownEditorSheet: some View {
        VStack(spacing: 16) {
            Text("修改考试倒计时")
                .font(.headline)
            TextField("考试名称", text: $editExamName)
                .textFieldStyle(.roundedBorder)
            DatePicker("目标日期", selection: $editExamDate, displayedComponents: .date)
            HStack {
                Button("取消") { isEditingCountdown = false }
                Spacer()
                Button("保存") {
                    storage.streak.examName = editExamName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "高职高考" : editExamName
                    storage.streak.examDate = SparkDateFormatter.todayString(date: editExamDate)
                    storage.save()
                    isEditingCountdown = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 340)
    }

    private func subjectEditorSheet(_ subj: SubjectScore) -> some View {
        VStack(spacing: 16) {
            Text("编辑 \(subj.name) 成绩目标")
                .font(.headline)
            TextField("当前分数", text: $editCurrentScore)
                .textFieldStyle(.roundedBorder)
            TextField("目标分数", text: $editTargetScore)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("取消") { editingSubject = nil }
                Spacer()
                Button("保存") {
                    if let idx = storage.subjects.firstIndex(where: { $0.id == subj.id }) {
                        storage.subjects[idx].currentScore = Double(editCurrentScore) ?? subj.currentScore
                        storage.subjects[idx].targetScore = Double(editTargetScore) ?? subj.targetScore
                        storage.save()
                    }
                    editingSubject = nil
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .frame(width: 320)
    }

    private func iconForSubject(_ subject: String) -> String {
        switch subject {
        case "语文": return "character.book.closed"
        case "数学": return "function"
        case "英语": return "a.book.closed"
        default: return "doc.richtext"
        }
    }

    private func colorForSubject(_ subject: String) -> Color {
        switch subject {
        case "语文": return .red
        case "数学": return .blue
        case "英语": return .purple
        default: return storage.accentColor
        }
    }
}

public struct ExamHostSessionView: View {
    public let quiz: HtmlQuizItem
    public var initialJumpQId: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var storage = SparkStorage.shared
    @State private var controller = ExamHostController()
    @State private var showScratchpadDrawer = false
    @State private var scratchpadBridge = PaperKitCanvasBridge(
        fileURL: SparkStorage.shared.paperKitURL(for: "exam_scratchpad.paperkit")
    )

    public init(quiz: HtmlQuizItem, initialJumpQId: String? = nil) {
        self.quiz = quiz
        self.initialJumpQId = initialJumpQId
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                SparkBadgeIcon(systemName: "doc.text.magnifyingglass", color: storage.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(quiz.title)
                        .font(.headline)
                    Text(controller.activeAiTasks > 0 ? "正在调用 AI 通道处理..." : "WebKit ExamHost 双向协议已连接")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if AppleSpeechService.shared.isSpeaking {
                    Button {
                        AppleSpeechService.shared.stop()
                    } label: {
                        Label("停止朗读", systemImage: "speaker.slash.fill")
                    }
                    .buttonStyle(.bordered)
                }
                Toggle(isOn: $showScratchpadDrawer) {
                    Label("PaperKit 草稿纸", systemImage: "pencil.tip.crop.circle")
                }
                .toggleStyle(.button)
                Button("退出刷题") {
                    Task { try? await scratchpadBridge.saveMarkup() }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)

            Divider()

            if let fileURL = storage.resolveQuizURL(quiz) {
                #if os(macOS)
                HStack(spacing: 0) {
                    ExamHostWebView(
                        url: fileURL,
                        controller: controller,
                        isDark: storage.preferDarkMode ?? (colorScheme == .dark)
                    )
                    if showScratchpadDrawer {
                        Divider()
                        scratchpadPane
                            .frame(width: 440)
                    }
                }
                #else
                ExamHostWebView(
                    url: fileURL,
                    controller: controller,
                    isDark: storage.preferDarkMode ?? (colorScheme == .dark)
                )
                .sheet(isPresented: $showScratchpadDrawer) {
                    NavigationStack {
                        scratchpadPane
                            .navigationTitle("原生演草纸")
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("完成") { showScratchpadDrawer = false }
                                }
                            }
                    }
                }
                #endif
            } else {
                ContentUnavailableView("找不到试卷文件", systemImage: "exclamationmark.triangle", description: Text("未找到 \(quiz.fileName)"))
            }
        }
        #if os(macOS)
        .frame(minWidth: 1020, minHeight: 700)
        #endif
        .onAppear {
            controller.pendingJumpQId = initialJumpQId
            controller.onOpenScratchpad = { _ in
                showScratchpadDrawer = true
            }
        }
    }

    private var scratchpadPane: some View {
        VStack(spacing: 8) {
            HStack {
                Text("原生 PaperKit 演草纸")
                    .font(.subheadline.bold())
                Spacer()
                Button("OCR 验算") {
                    Task {
                        if let cg = await scratchpadBridge.renderSnapshotCGImage(),
                           let res = try? await AppleVisionService.recognizeText(from: cg) {
                            let msg = res.mathEvaluation ?? res.fullText
                            storage.showToast(msg.isEmpty ? "未识别到手写算式" : "识别结果：\(msg)")
                        }
                    }
                }
                .buttonStyle(.bordered)
                Button("保存") {
                    Task {
                        try? await scratchpadBridge.saveMarkup()
                        storage.showToast("草稿已保存")
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            PaperKitCanvasView(bridge: scratchpadBridge, isEditable: true)
        }
    }
}
