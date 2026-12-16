import Foundation
import Observation
import SwiftUI

public struct SparkBackupSnapshot: Codable {
    public var subjects: [SubjectScore]
    public var notes: [NoteItem]
    public var streak: StreakRecord
    public var quizzes: [HtmlQuizItem]
    public var aiSettings: AiSettings
    public var ttsPreferences: TtsPreferences
    public var modelUsages: [ModelTokenUsage]
    public var tokenLogs: [TokenUsageLogItem]
    public var liquidGlassEnabled: Bool
    public var selectedPaletteId: String
}

@MainActor
@Observable
public final class SparkStorage {
    public static let shared = SparkStorage()

    public var subjects: [SubjectScore]
    public var notes: [NoteItem]
    public var streak: StreakRecord
    public var quizzes: [HtmlQuizItem]
    public var aiSettings: AiSettings
    public var ttsPreferences: TtsPreferences
    public var modelUsages: [ModelTokenUsage]
    public var tokenLogs: [TokenUsageLogItem]
    public var liquidGlassEnabled: Bool
    public var selectedPaletteId: String
    public var preferDarkMode: Bool? // nil = follow system
    public var statusToast: String?

    public let dataDirectory: URL
    public let paperKitDirectory: URL
    public let imagesDirectory: URL

    private let stateFileURL: URL

    private init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let baseDir = appSupport.appendingPathComponent("SparkExamApple", isDirectory: true)
        self.dataDirectory = baseDir
        self.paperKitDirectory = baseDir.appendingPathComponent("PaperKitNotes", isDirectory: true)
        self.imagesDirectory = baseDir.appendingPathComponent("ScannedImages", isDirectory: true)
        self.stateFileURL = baseDir.appendingPathComponent("spark_state.json")

        try? fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: paperKitDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)

        self.subjects = Self.defaultSubjects()
        self.notes = Self.defaultNotes()
        self.streak = StreakRecord()
        self.quizzes = Self.defaultQuizzes()
        self.aiSettings = AiSettings()
        self.ttsPreferences = TtsPreferences()
        self.modelUsages = []
        self.tokenLogs = []
        self.liquidGlassEnabled = true
        self.selectedPaletteId = "fire"
        self.preferDarkMode = nil

        loadFromDisk()
    }

    public var accentColor: Color {
        let hex = SparkPalettes.all.first(where: { $0.id == selectedPaletteId })?.hex ?? 0xE11D48
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }

    public func showToast(_ message: String) {
        statusToast = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            if self.statusToast == message {
                self.statusToast = nil
            }
        }
    }

    public func save() {
        let snapshot = SparkBackupSnapshot(
            subjects: subjects,
            notes: notes,
            streak: streak,
            quizzes: quizzes,
            aiSettings: aiSettings,
            ttsPreferences: ttsPreferences,
            modelUsages: modelUsages,
            tokenLogs: Array(tokenLogs.prefix(300)),
            liquidGlassEnabled: liquidGlassEnabled,
            selectedPaletteId: selectedPaletteId
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(snapshot)
            try data.write(to: stateFileURL, options: .atomic)
        } catch {
            // Silently preserve in-memory state if disk write fails
        }
    }

    public func loadFromDisk() {
        guard let data = try? Data(contentsOf: stateFileURL),
              let snapshot = try? JSONDecoder().decode(SparkBackupSnapshot.self, from: data) else {
            return
        }
        if !snapshot.subjects.isEmpty { subjects = snapshot.subjects }
        notes = snapshot.notes
        streak = snapshot.streak
        if !snapshot.quizzes.isEmpty { quizzes = snapshot.quizzes }
        aiSettings = snapshot.aiSettings
        ttsPreferences = snapshot.ttsPreferences
        modelUsages = snapshot.modelUsages
        tokenLogs = snapshot.tokenLogs
        liquidGlassEnabled = snapshot.liquidGlassEnabled
        selectedPaletteId = snapshot.selectedPaletteId
    }

    public func exportBackupData() throws -> Data {
        let snapshot = SparkBackupSnapshot(
            subjects: subjects,
            notes: notes,
            streak: streak,
            quizzes: quizzes,
            aiSettings: aiSettings,
            ttsPreferences: ttsPreferences,
            modelUsages: modelUsages,
            tokenLogs: Array(tokenLogs.prefix(300)),
            liquidGlassEnabled: liquidGlassEnabled,
            selectedPaletteId: selectedPaletteId
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    public func importBackupData(_ data: Data) throws {
        let snapshot = try JSONDecoder().decode(SparkBackupSnapshot.self, from: data)
        if !snapshot.subjects.isEmpty { subjects = snapshot.subjects }
        notes = snapshot.notes
        streak = snapshot.streak
        if !snapshot.quizzes.isEmpty { quizzes = snapshot.quizzes }
        aiSettings = snapshot.aiSettings
        ttsPreferences = snapshot.ttsPreferences
        modelUsages = snapshot.modelUsages
        tokenLogs = snapshot.tokenLogs
        liquidGlassEnabled = snapshot.liquidGlassEnabled
        selectedPaletteId = snapshot.selectedPaletteId
        save()
        showToast("备份数据已恢复")
    }

    // MARK: - ExamHost Actions

    public func checkInToday() {
        let today = SparkDateFormatter.todayString()
        if !streak.checkedInDates.contains(today) {
            streak.checkedInDates.insert(today)
            save()
        }
    }

    public func updateScore(subject: String, score: Double) {
        if let idx = subjects.firstIndex(where: { $0.name == subject }) {
            subjects[idx].currentScore = score
        }
        checkInToday()
        save()
    }

    public func upsertWrongNote(
        subject: String,
        qId: String,
        chapter: String,
        stem: String,
        myAns: String,
        rightAns: String,
        analysis: String
    ) {
        let now = Date().timeIntervalSince1970
        let today = SparkDateFormatter.todayString()
        if let idx = notes.firstIndex(where: { $0.qId == qId && !$0.isDeleted }) {
            notes[idx].myAns = myAns
            notes[idx].rightAns = rightAns
            notes[idx].analysis = analysis
            notes[idx].timestamp = now
            notes[idx].sourceType = "WRONG"
        } else {
            let item = NoteItem(
                id: "wrong_\(qId)_\(Int(now))",
                title: "【错题】\(chapter) · 第 \(qId) 题",
                content: stem,
                dateText: today,
                timestamp: now,
                subject: subject,
                tags: ["错题", chapter, subject],
                sourceType: "WRONG",
                qId: qId,
                chapter: chapter,
                myAns: myAns,
                rightAns: rightAns,
                analysis: analysis
            )
            notes.insert(item, at: 0)
        }
        checkInToday()
        save()
        showToast("已自动收录至错题笔记本")
    }

    public func toggleStarNote(
        subject: String,
        qId: String,
        title: String,
        content: String,
        isStarred: Bool,
        tags: [String]
    ) {
        if let idx = notes.firstIndex(where: { $0.qId == qId && !$0.isDeleted }) {
            notes[idx].isStarred = isStarred
        } else if isStarred {
            var mergedTags = tags
            if !mergedTags.contains("收藏") { mergedTags.insert("收藏", at: 0) }
            let item = NoteItem(
                id: "star_\(qId)_\(Int(Date().timeIntervalSince1970))",
                title: "【重点收藏】\(title)",
                content: content,
                isStarred: true,
                subject: subject,
                tags: mergedTags,
                sourceType: "STAR",
                qId: qId
            )
            notes.insert(item, at: 0)
        }
        save()
        showToast(isStarred ? "已加入备战重点星标笔记" : "已取消星标")
    }

    public func recordTokenUsage(
        subject: String,
        qId: String,
        locationLabel: String,
        actionType: String,
        modelId: String,
        promptTokens: Int,
        completionTokens: Int,
        estimatedCostYuan: Double
    ) {
        if let idx = modelUsages.firstIndex(where: { $0.modelId.caseInsensitiveCompare(modelId) == .orderedSame }) {
            modelUsages[idx].callCount += 1
            modelUsages[idx].promptTokens += promptTokens
            modelUsages[idx].completionTokens += completionTokens
        } else {
            modelUsages.append(
                ModelTokenUsage(
                    modelId: modelId,
                    callCount: 1,
                    promptTokens: promptTokens,
                    completionTokens: completionTokens
                )
            )
        }

        let log = TokenUsageLogItem(
            subject: subject,
            qId: qId,
            locationLabel: locationLabel,
            actionType: actionType,
            modelId: modelId,
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            estimatedCostYuan: estimatedCostYuan
        )
        tokenLogs.insert(log, at: 0)
        if tokenLogs.count > 300 {
            tokenLogs = Array(tokenLogs.prefix(300))
        }
        save()
    }

    public func clearTokenUsage() {
        modelUsages = []
        tokenLogs = []
        save()
        showToast("已清空 Token 统计记录")
    }

    public func paperKitURL(for fileName: String) -> URL {
        paperKitDirectory.appendingPathComponent(fileName)
    }

    public func createNote(title: String, subject: String, content: String = "", withPaperKit: Bool = true) -> NoteItem {
        let id = UUID().uuidString
        let pkName = withPaperKit ? "\(id).paperkit" : nil
        let note = NoteItem(
            id: id,
            title: title,
            content: content,
            paperKitFileName: pkName,
            subject: subject,
            tags: withPaperKit ? ["苹果原生手写"] : [],
            sourceType: "MANUAL"
        )
        notes.insert(note, at: 0)
        save()
        return note
    }

    public func moveToTrash(_ noteId: String) {
        if let idx = notes.firstIndex(where: { $0.id == noteId }) {
            notes[idx].deletedAt = Date().timeIntervalSince1970
            save()
        }
    }

    public func restoreFromTrash(_ noteId: String) {
        if let idx = notes.firstIndex(where: { $0.id == noteId }) {
            notes[idx].deletedAt = nil
            save()
        }
    }

    public func permanentlyDelete(_ noteId: String) {
        if let idx = notes.firstIndex(where: { $0.id == noteId }) {
            if let pk = notes[idx].paperKitFileName {
                try? FileManager.default.removeItem(at: paperKitURL(for: pk))
            }
            notes.remove(at: idx)
            save()
        }
    }

    public func importCustomHtmlQuiz(from url: URL, subject: String) {
        let destName = "\(UUID().uuidString)_\(url.lastPathComponent)"
        let destDir = dataDirectory.appendingPathComponent("ImportedQuizzes", isDirectory: true)
        try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let destURL = destDir.appendingPathComponent(destName)
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: url, to: destURL)
            let title = url.deletingPathExtension().lastPathComponent
            let item = HtmlQuizItem(
                title: title,
                subject: subject,
                fileName: destName,
                isBundled: false,
                customFilePath: destURL.path
            )
            quizzes.insert(item, at: 0)
            save()
            showToast("已导入试卷：\(title)")
        } catch {
            showToast("导入试卷失败：\(error.localizedDescription)")
        }
    }

    public func resolveQuizURL(_ quiz: HtmlQuizItem) -> URL? {
        if !quiz.isBundled, let customPath = quiz.customFilePath {
            let u = URL(fileURLWithPath: customPath)
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return ResourceLocator.url(forResource: quiz.fileName)
    }

    // MARK: - Defaults

    private static func defaultSubjects() -> [SubjectScore] {
        [
            SubjectScore(id: "chinese", name: "语文", currentScore: 0, targetScore: 130, remarks: "重点攻克文言文实词虚词与现代文阅读，每周练一篇实用文写作。"),
            SubjectScore(id: "math", name: "数学", currentScore: 0, targetScore: 135, remarks: "强化三角函数、数列与立体几何大题，配合 PaperKit 原生草稿与本地变式反复练。"),
            SubjectScore(id: "english", name: "英语", currentScore: 0, targetScore: 130, remarks: "每日巩固核心考纲词汇，配合原生系统语音朗读精听历年真题。")
        ]
    }

    private static func defaultQuizzes() -> [HtmlQuizItem] {
        [
            HtmlQuizItem(id: "builtin_chinese", title: "语文全真题库与模考", subject: "语文", fileName: "语文.html"),
            HtmlQuizItem(id: "builtin_math", title: "数火全真题库与模考", subject: "数学", fileName: "数火.html"),
            HtmlQuizItem(id: "builtin_english", title: "英语火全真题库与模考", subject: "英语", fileName: "英语火.html")
        ]
    }

    private static func defaultNotes() -> [NoteItem] {
        [
            NoteItem(
                id: "welcome_paperkit_note",
                title: "苹果原生 PaperKit 手写笔记示例",
                content: "点击右上角「PaperKit 画布」即可使用苹果原生无边记同款手写笔迹、形状插入、文本框与跨图识字功能。",
                paperKitFileName: "welcome_paperkit_note.paperkit",
                isStarred: true,
                subject: "数学",
                tags: ["示例", "PaperKit", "Math Notes"],
                sourceType: "MANUAL"
            )
        ]
    }
}

public enum ResourceLocator {
    public static func url(forResource name: String) -> URL? {
        let baseName = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension

        if let resURL = Bundle.main.url(forResource: baseName, withExtension: ext.isEmpty ? nil : ext) {
            return resURL
        }
        if let bundleRes = Bundle.main.resourceURL?.appendingPathComponent(name),
           FileManager.default.fileExists(atPath: bundleRes.path) {
            return bundleRes
        }
        // Fallback for `swift run` development directory
        let fm = FileManager.default
        let candidates = [
            URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/\(name)"),
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/\(name)")
        ]
        for url in candidates where fm.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }
}
