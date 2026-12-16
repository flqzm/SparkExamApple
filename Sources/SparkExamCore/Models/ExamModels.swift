import Foundation

public struct SubjectScore: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var currentScore: Double
    public var targetScore: Double
    public var remarks: String

    public init(id: String, name: String, currentScore: Double, targetScore: Double, remarks: String = "") {
        self.id = id
        self.name = name
        self.currentScore = currentScore
        self.targetScore = targetScore
        self.remarks = remarks
    }

    public var scoreGap: Double { max(0, targetScore - currentScore) }
    public var progress: Double {
        guard targetScore > 0 else { return 0 }
        return min(1, max(0, currentScore / targetScore))
    }
}

public enum NotesFilterTab: String, CaseIterable, Identifiable, Sendable {
    case all = "全部笔记"
    case wrongBook = "错题本"
    case starred = "星标重点"
    case recycleBin = "回收站"

    public var id: String { rawValue }
}

public struct NoteItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var content: String
    public var imagePath: String?
    public var paperKitFileName: String?
    public var ocrExtractedText: String?
    public var isStarred: Bool
    public var dateText: String
    public var timestamp: TimeInterval
    public var deletedAt: TimeInterval?
    public var subject: String
    public var tags: [String]
    public var sourceType: String // "MANUAL", "WRONG", "STAR", "SCAN"
    public var qId: String?
    public var chapter: String?
    public var myAns: String?
    public var rightAns: String?
    public var analysis: String?
    public var userRemarks: String?

    public init(
        id: String = UUID().uuidString,
        title: String,
        content: String = "",
        imagePath: String? = nil,
        paperKitFileName: String? = nil,
        ocrExtractedText: String? = nil,
        isStarred: Bool = false,
        dateText: String = SparkDateFormatter.todayString(),
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        deletedAt: TimeInterval? = nil,
        subject: String = "语文",
        tags: [String] = [],
        sourceType: String = "MANUAL",
        qId: String? = nil,
        chapter: String? = nil,
        myAns: String? = nil,
        rightAns: String? = nil,
        analysis: String? = nil,
        userRemarks: String? = nil
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.imagePath = imagePath
        self.paperKitFileName = paperKitFileName
        self.ocrExtractedText = ocrExtractedText
        self.isStarred = isStarred
        self.dateText = dateText
        self.timestamp = timestamp
        self.deletedAt = deletedAt
        self.subject = subject
        self.tags = tags
        self.sourceType = sourceType
        self.qId = qId
        self.chapter = chapter
        self.myAns = myAns
        self.rightAns = rightAns
        self.analysis = analysis
        self.userRemarks = userRemarks
    }

    public var isDeleted: Bool { deletedAt != nullValue }
    private var nullValue: TimeInterval? { nil }

    public var daysUntilPurge: Int {
        guard let deletedAt else { return 30 }
        let elapsed = Date().timeIntervalSince1970 - deletedAt
        let thirtyDays: TimeInterval = 30 * 24 * 60 * 60
        let remaining = Int((thirtyDays - elapsed) / (24 * 60 * 60))
        return min(30, max(0, remaining))
    }
}

public struct StreakRecord: Codable, Equatable, Sendable {
    public var checkedInDates: Set<String>
    public var examName: String
    public var examDate: String
    public var reminderHour: Int
    public var reminderMinute: Int
    public var reminderEnabled: Bool

    public init(
        checkedInDates: Set<String> = [],
        examName: String = "高职高考",
        examDate: String = "2027-01-10",
        reminderHour: Int = 20,
        reminderMinute: Int = 30,
        reminderEnabled: Bool = true
    ) {
        self.checkedInDates = checkedInDates
        self.examName = examName
        self.examDate = examDate
        self.reminderHour = reminderHour
        self.reminderMinute = reminderMinute
        self.reminderEnabled = reminderEnabled
    }

    public var streakDays: Int {
        SparkDateFormatter.calculateStreak(dates: checkedInDates)
    }

    public var completedWeeks: Int { streakDays / 7 }
    public var completedMonths: Int { streakDays / 30 }

    public var daysRemaining: Int {
        SparkDateFormatter.daysRemaining(until: examDate)
    }
}

public struct HtmlQuizItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var subject: String
    public var fileName: String
    public var isBundled: Bool
    public var customFilePath: String?
    public var importedTime: TimeInterval

    public init(
        id: String = UUID().uuidString,
        title: String,
        subject: String,
        fileName: String,
        isBundled: Bool = true,
        customFilePath: String? = nil,
        importedTime: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.id = id
        self.title = title
        self.subject = subject
        self.fileName = fileName
        self.isBundled = isBundled
        self.customFilePath = customFilePath
        self.importedTime = importedTime
    }
}

public let defaultGlobalConstraint = """
【考纲与输出总则】
1. 考纲边界：严格限定在当前科目考试大纲范围内（如广东“3+证书”高职高考题型与难度，严禁引入超纲知识，例如高职高考数学不考导数压轴、英语书面表达正文约40词、语文注重基础与实用文）。
2. 纯JSON输出纪律：只输出严格合法的单层/嵌套JSON对象，严禁输出任何问候语、开场白、解释性废话或Markdown包裹标识（如```json）。
3. LaTeX公式规范：数学理科公式必须成对使用 $...$ 包裹，JSON字符串内所有反斜杠必须正确进行双反斜杠转义（如 \\\\frac{a}{b}、\\\\sqrt{x}）。
"""

public struct AiSettings: Codable, Equatable, Sendable {
    public var globalConstraint: String
    public var gradeBaseUrl: String
    public var gradeApiKey: String
    public var gradeModelName: String
    public var gradeTemperature: Double
    public var gradePlatform: String
    public var gradeDisableThinking: Bool

    public var reuseGradeConfig: Bool
    public var generateBaseUrl: String
    public var generateApiKey: String
    public var generateModelName: String
    public var generateTemperature: Double
    public var generatePlatform: String

    public init(
        globalConstraint: String = defaultGlobalConstraint,
        gradeBaseUrl: String = "https://dashscope.aliyuncs.com/compatible-mode/v1",
        gradeApiKey: String = "",
        gradeModelName: String = "qwen3.7-flash",
        gradeTemperature: Double = 0.1,
        gradePlatform: String = "aliyun",
        gradeDisableThinking: Bool = true,
        reuseGradeConfig: Bool = true,
        generateBaseUrl: String = "https://dashscope.aliyuncs.com/compatible-mode/v1",
        generateApiKey: String = "",
        generateModelName: String = "qwen3.7-flash",
        generateTemperature: Double = 0.4,
        generatePlatform: String = "aliyun"
    ) {
        self.globalConstraint = globalConstraint
        self.gradeBaseUrl = gradeBaseUrl
        self.gradeApiKey = gradeApiKey
        self.gradeModelName = gradeModelName
        self.gradeTemperature = gradeTemperature
        self.gradePlatform = gradePlatform
        self.gradeDisableThinking = gradeDisableThinking
        self.reuseGradeConfig = reuseGradeConfig
        self.generateBaseUrl = generateBaseUrl
        self.generateApiKey = generateApiKey
        self.generateModelName = generateModelName
        self.generateTemperature = generateTemperature
        self.generatePlatform = generatePlatform
    }

    public var effectiveGenerateBaseUrl: String { reuseGradeConfig ? gradeBaseUrl : generateBaseUrl }
    public var effectiveGenerateApiKey: String { reuseGradeConfig ? gradeApiKey : generateApiKey }
}

public struct PlatformPreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let badge: String
    public let description: String
    public let baseUrl: String
    public let defaultGradeModel: String
    public let defaultGenerateModel: String
    public let getKeyUrl: String
    public let recommendedGradeModels: [String]
    public let recommendedGenerateModels: [String]

    public static let allPresets: [PlatformPreset] = [
        PlatformPreset(
            id: "aliyun",
            name: "阿里云百炼",
            badge: "通义千问·首推",
            description: "通义千问官方统一 API 平台 · 含新人 100 万 Tokens 免费试用额度",
            baseUrl: "https://dashscope.aliyuncs.com/compatible-mode/v1",
            defaultGradeModel: "qwen3.7-flash",
            defaultGenerateModel: "qwen3.7-flash",
            getKeyUrl: "https://www.aliyun.com/minisite/goods?userCode=hv7ms3u7",
            recommendedGradeModels: ["qwen3.7-flash", "qwen3.7-plus", "qwen4-max"],
            recommendedGenerateModels: ["qwen3.7-flash", "qwen3.7-plus", "qwen4-max"]
        ),
        PlatformPreset(
            id: "zhipu",
            name: "智谱 AI",
            badge: "含免费体验模型",
            description: "手机端注册实名即可领 Key · 含免费轻量模型与高性能推理模型",
            baseUrl: "https://open.bigmodel.cn/api/paas/v4",
            defaultGradeModel: "glm-4.7-flash",
            defaultGenerateModel: "glm-5.3",
            getKeyUrl: "https://open.bigmodel.cn/apikey/platform",
            recommendedGradeModels: ["glm-4.7-flash", "glm-4-flash-250414", "glm-4.7-flashx", "glm-5.3-flash", "glm-5.3"],
            recommendedGenerateModels: ["glm-5.3", "glm-5.3-flash", "glm-4.7-flashx"]
        ),
        PlatformPreset(
            id: "volcengine",
            name: "火山方舟 (豆包)",
            badge: "送50万Tokens",
            description: "豆包官方 API · 每款模型送 50 万免费 Tokens",
            baseUrl: "https://ark.cn-beijing.volces.com/api/v3",
            defaultGradeModel: "Doubao-Seed-2.1-turbo",
            defaultGenerateModel: "Doubao-Seed-2.1-turbo",
            getKeyUrl: "https://console.volcengine.com/ark",
            recommendedGradeModels: ["Doubao-Seed-2.1-turbo", "Doubao-Seed-2.1-pro"],
            recommendedGenerateModels: ["Doubao-Seed-2.1-turbo", "Doubao-Seed-2.1-pro"]
        ),
        PlatformPreset(
            id: "kimi",
            name: "Kimi 开放平台",
            badge: "送15元代金券",
            description: "月之暗面官方 · 长文本阅读理解稳定",
            baseUrl: "https://api.moonshot.cn/v1",
            defaultGradeModel: "kimi-k3.1-pro-highspeed",
            defaultGenerateModel: "kimi-k3.1-pro",
            getKeyUrl: "https://platform.kimi.com/docs/get-api-key",
            recommendedGradeModels: ["kimi-k3.1-pro-highspeed", "kimi-k3.1-pro"],
            recommendedGenerateModels: ["kimi-k3.1-pro", "kimi-k3.1-pro-highspeed"]
        ),
        PlatformPreset(
            id: "deepseek",
            name: "DeepSeek 官方",
            badge: "逻辑推理强",
            description: "数学与逻辑推理强 · 按量付费（闲时半价）",
            baseUrl: "https://api.deepseek.com/v1",
            defaultGradeModel: "deepseek-flash",
            defaultGenerateModel: "deepseek-v4-pro",
            getKeyUrl: "https://platform.deepseek.com/",
            recommendedGradeModels: ["deepseek-flash", "deepseek-v4-pro"],
            recommendedGenerateModels: ["deepseek-v4-pro", "deepseek-flash"]
        ),
        PlatformPreset(
            id: "siliconflow",
            name: "硅基流动",
            badge: "聚合开源模型",
            description: "聚合开源轻量模型 · 新户赠送 14 元额度",
            baseUrl: "https://api.siliconflow.cn/v1",
            defaultGradeModel: "THUDM/GLM-Z1-9B-0414",
            defaultGenerateModel: "zai-org/GLM-5.3",
            getKeyUrl: "https://cloud.siliconflow.cn/me/account/ak",
            recommendedGradeModels: ["THUDM/GLM-Z1-9B-0414", "zai-org/GLM-5.3-Flash"],
            recommendedGenerateModels: ["zai-org/GLM-5.3", "zai-org/GLM-5.3-Flash"]
        ),
        PlatformPreset(
            id: "custom",
            name: "自定义中转站",
            badge: "OpenAI兼容",
            description: "自定义 One-API / New-API 等 OpenAI 兼容接口",
            baseUrl: "https://api.openai.com/v1",
            defaultGradeModel: "gpt-4o-mini",
            defaultGenerateModel: "gemini-2.5-flash",
            getKeyUrl: "",
            recommendedGradeModels: ["gpt-4o-mini", "gemini-2.5-flash"],
            recommendedGenerateModels: ["gemini-2.5-flash", "gpt-4o-mini"]
        )
    ]
}

public struct ModelPriceMeta: Identifiable, Sendable {
    public var id: String { modelId }
    public let modelId: String
    public let platform: String
    public let inputPerM: Double
    public let outputPerM: Double
    public let isFree: Bool
    public let speedText: String
    public let badgeText: String
    public let freeNote: String

    public init(
        modelId: String,
        platform: String,
        inputPerM: Double,
        outputPerM: Double,
        isFree: Bool = false,
        speedText: String,
        badgeText: String,
        freeNote: String = ""
    ) {
        self.modelId = modelId
        self.platform = platform
        self.inputPerM = inputPerM
        self.outputPerM = outputPerM
        self.isFree = isFree
        self.speedText = speedText
        self.badgeText = badgeText
        self.freeNote = freeNote
    }

    public var singleQuestionCost: Double {
        (500 * inputPerM + 180 * outputPerM) / 1_000_000.0
    }

    public var estimatedQuestionsPerYuan: Int {
        if isFree || singleQuestionCost <= 0 { return 99999 }
        return Int(1.0 / singleQuestionCost)
    }
}

public enum ModelPricing {
    public static let allPresets: [ModelPriceMeta] = [
        ModelPriceMeta(
            modelId: "qwen3.7-flash",
            platform: "千问",
            inputPerM: 0.2,
            outputPerM: 0.8,
            speedText: "极快 (1~2s)",
            badgeText: "首推 · 又快又准又省",
            freeNote: "新客送 100 万 Tokens（90 天有效，约可改 1,470 次）"
        ),
        ModelPriceMeta(
            modelId: "qwen3.7-plus",
            platform: "千问",
            inputPerM: 0.8,
            outputPerM: 2.7,
            speedText: "较快 (2~4s)",
            badgeText: "进阶 · 复杂数学变式",
            freeNote: "新客送 100 万 Tokens（90 天有效）"
        ),
        ModelPriceMeta(
            modelId: "qwen4-max",
            platform: "千问",
            inputPerM: 1.6,
            outputPerM: 6.4,
            speedText: "标准 (3~6s)",
            badgeText: "旗舰 · 成本较高",
            freeNote: "新客送 100 万 Tokens（90 天有效）"
        ),
        ModelPriceMeta(
            modelId: "glm-4.7-flash",
            platform: "智谱",
            inputPerM: 0.0,
            outputPerM: 0.0,
            isFree: true,
            speedText: "慢 (均耗 ~12s)",
            badgeText: "不推荐主力 (吻合度低)",
            freeNote: "名义免费但极易 429 限流、耗时慢，仅作应急体验"
        ),
        ModelPriceMeta(
            modelId: "glm-4-flash-250414",
            platform: "智谱",
            inputPerM: 0.0,
            outputPerM: 0.0,
            isFree: true,
            speedText: "慢 (~12s)",
            badgeText: "免费体验",
            freeNote: "名义免费但极易 429 限流，仅作应急体验"
        ),
        ModelPriceMeta(
            modelId: "glm-4.7-flashx",
            platform: "智谱",
            inputPerM: 0.5,
            outputPerM: 3.0,
            speedText: "极快",
            badgeText: "极速进阶"
        ),
        ModelPriceMeta(
            modelId: "glm-5.3-flash",
            platform: "智谱",
            inputPerM: 0.8,
            outputPerM: 2.8,
            speedText: "较快",
            badgeText: "千亿基础"
        ),
        ModelPriceMeta(
            modelId: "glm-5.3",
            platform: "智谱",
            inputPerM: 8.0,
            outputPerM: 28.0,
            speedText: "较慢",
            badgeText: "大参数旗舰"
        ),
        ModelPriceMeta(
            modelId: "deepseek-flash",
            platform: "DeepSeek",
            inputPerM: 2.0,
            outputPerM: 8.0,
            speedText: "快",
            badgeText: "DeepSeek 官方"
        ),
        ModelPriceMeta(
            modelId: "Doubao-Seed-2.1-turbo",
            platform: "火山引擎",
            inputPerM: 6.0,
            outputPerM: 30.0,
            speedText: "较快",
            badgeText: "火山引擎"
        ),
        ModelPriceMeta(
            modelId: "THUDM/GLM-Z1-9B-0414",
            platform: "硅基流动",
            inputPerM: 0.0,
            outputPerM: 0.0,
            isFree: true,
            speedText: "快",
            badgeText: "开源轻量",
            freeNote: "轻量免费 / 新户送 14 元额度"
        )
    ]

    public static func findMeta(_ modelId: String) -> ModelPriceMeta? {
        let clean = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        return allPresets.first(where: { $0.modelId.caseInsensitiveCompare(clean) == .orderedSame })
            ?? allPresets.first(where: { clean.localizedCaseInsensitiveContains($0.modelId) })
    }

    public static func estimateCostYuan(modelId: String, promptTokens: Int, completionTokens: Int) -> Double {
        if let meta = findMeta(modelId) {
            if meta.isFree { return 0 }
            return (Double(promptTokens) * meta.inputPerM + Double(completionTokens) * meta.outputPerM) / 1_000_000.0
        }
        return (Double(promptTokens) * 0.8 + Double(completionTokens) * 2.0) / 1_000_000.0
    }
}

public struct ModelTokenUsage: Codable, Identifiable, Equatable, Sendable {
    public var id: String { modelId }
    public var modelId: String
    public var callCount: Int
    public var promptTokens: Int
    public var completionTokens: Int

    public var totalTokens: Int { promptTokens + completionTokens }
}

public struct TokenUsageLogItem: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var timestamp: TimeInterval
    public var subject: String
    public var qId: String
    public var locationLabel: String
    public var actionType: String
    public var modelId: String
    public var promptTokens: Int
    public var completionTokens: Int
    public var estimatedCostYuan: Double

    public var totalTokens: Int { promptTokens + completionTokens }

    public init(
        id: String = UUID().uuidString,
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        subject: String,
        qId: String,
        locationLabel: String,
        actionType: String,
        modelId: String,
        promptTokens: Int,
        completionTokens: Int,
        estimatedCostYuan: Double
    ) {
        self.id = id
        self.timestamp = timestamp
        self.subject = subject
        self.qId = qId
        self.locationLabel = locationLabel
        self.actionType = actionType
        self.modelId = modelId
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.estimatedCostYuan = estimatedCostYuan
    }
}

public struct TtsPreferences: Codable, Equatable, Sendable {
    public var speechRate: Float
    public var englishAccent: String
    public var normalizeMathSymbols: Bool

    public init(speechRate: Float = 1.0, englishAccent: String = "en-US", normalizeMathSymbols: Bool = true) {
        self.speechRate = speechRate
        self.englishAccent = englishAccent
        self.normalizeMathSymbols = normalizeMathSymbols
    }
}

public struct SparkThemePalette: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let hex: UInt32
}

public enum SparkPalettes {
    public static let all: [SparkThemePalette] = [
        SparkThemePalette(id: "fire", name: "薪火红", hex: 0xE11D48),
        SparkThemePalette(id: "azure", name: "琉璃蓝", hex: 0x0284C7),
        SparkThemePalette(id: "jade", name: "翡翠青", hex: 0x059669),
        SparkThemePalette(id: "aurora", name: "极光紫", hex: 0x7C3AED),
        SparkThemePalette(id: "amber", name: "晨曦金", hex: 0xD97706),
        SparkThemePalette(id: "sakura", name: "桃花粉", hex: 0xDB2777),
        SparkThemePalette(id: "graphite", name: "暗夜深灰", hex: 0x475569)
    ]
}

public enum SparkDateFormatter {
    private static let dayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    public static func todayString(date: Date = Date()) -> String {
        dayFormatter.string(from: date)
    }

    public static func dateString(daysAgo: Int, from baseDate: Date = Date()) -> String {
        let cal = Calendar.current
        let target = cal.date(byAdding: .day, value: -daysAgo, to: baseDate) ?? baseDate
        return dayFormatter.string(from: target)
    }

    public static func daysRemaining(until targetDateStr: String) -> Int {
        guard let target = dayFormatter.date(from: targetDateStr) else { return 120 }
        let cal = Calendar.current
        let startToday = cal.startOfDay(for: Date())
        let startTarget = cal.startOfDay(for: target)
        let comps = cal.dateComponents([.day], from: startToday, to: startTarget)
        return max(0, comps.day ?? 0)
    }

    public static func calculateStreak(dates: Set<String>) -> Int {
        guard !dates.isEmpty else { return 0 }
        let cal = Calendar.current
        var cursor = cal.startOfDay(for: Date())
        let today = dayFormatter.string(from: cursor)
        if !dates.contains(today) {
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
            let yesterday = dayFormatter.string(from: cursor)
            guard dates.contains(yesterday) else { return 0 }
        }
        var streak = 0
        while dates.contains(dayFormatter.string(from: cursor)) {
            streak += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        return streak
    }
}
