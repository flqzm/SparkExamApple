import Foundation

public struct BreakdownPoint: Codable, Equatable, Sendable {
    public var point: String
    public var got: Double
    public var max: Double
    public var comment: String
}

public struct GradeOutcome: Sendable {
    public var ok: Bool
    public var score: Double = 0
    public var maxScore: Double = 0
    public var breakdown: [BreakdownPoint] = []
    public var feedback: String = ""
    public var error: String?

    public func toResultDictionary() -> [String: Any] {
        [
            "score": score,
            "maxScore": maxScore,
            "breakdown": breakdown.map {
                [
                    "point": $0.point,
                    "got": $0.got,
                    "max": $0.max,
                    "comment": $0.comment
                ] as [String: Any]
            },
            "feedback": feedback
        ]
    }
}

public struct VariantOutcome: Sendable {
    public var ok: Bool
    public var questionJSONString: String?
    public var checkValid: Bool = true
    public var checkReason: String = ""
    public var error: String?
}

public struct PingTestResult: Sendable {
    public var ok: Bool
    public var latencyMs: Int
    public var message: String
}

public enum AiGradingService {
    private static func normalizeChatEndpoint(_ baseUrl: String) -> String {
        var base = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        return base.hasSuffix("/chat/completions") ? base : "\(base)/chat/completions"
    }

    private static func normalizeModelsEndpoint(_ baseUrl: String) -> String {
        var base = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix("/chat/completions") {
            base = String(base.dropLast("/chat/completions".count))
        }
        return base.hasSuffix("/models") ? base : "\(base)/models"
    }

    public static func cleanLlmJsonOutput(_ raw: String) -> String {
        var content = raw.replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if content.lowercased().hasPrefix("```json") {
            content = String(content.dropFirst(7))
        } else if content.hasPrefix("```") {
            content = String(content.dropFirst(3))
        }
        if content.hasSuffix("```") {
            content = String(content.dropLast(3))
        }
        content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = content.firstIndex(of: "{"),
           let last = content.lastIndex(of: "}"),
           first <= last {
            return String(content[first...last]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return content
    }

    private static func postJSON(endpoint: String, apiKey: String, body: [String: Any], timeout: TimeInterval = 25) async throws -> (Int, Data) {
        guard let url = URL(string: endpoint) else {
            throw NSError(domain: "SparkAI", code: -1, userInfo: [NSLocalizedDescriptionKey: "无效的接口地址：\(endpoint)"])
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("SparkExam-Apple/2.4.0", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (code, data)
    }

    public static func gradeSubjective(settings: AiSettings, payloadJson: String) async -> GradeOutcome {
        let apiKey = settings.gradeApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseUrl = settings.gradeBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = settings.gradeModelName.trimmingCharacters(in: .whitespacesAndNewlines)

        if apiKey.isEmpty {
            return GradeOutcome(ok: false, error: "请先在「控制中心 → AI 设置」中配置批改通道 API Key")
        }
        if apiKey.contains("*") || apiKey.contains("...") {
            return GradeOutcome(ok: false, error: "检测到 API Key 包含脱敏掩码（*），请在平台控制台复制完整密钥")
        }

        guard let payloadData = payloadJson.data(using: .utf8),
              let payload = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any] else {
            return GradeOutcome(ok: false, error: "题干数据格式解析失败")
        }

        let subject = payload["subject"] as? String ?? "通用学科"
        let qId = (payload["qId"] as? String) ?? (payload["id"] as? String) ?? ""
        let chapter = payload["chapter"] as? String ?? ""
        let stem = payload["stem"] as? String ?? ""
        let standardAnswer = payload["standardAnswer"] as? String ?? ""
        let userAnswer = payload["userAnswer"] as? String ?? ""
        let rubricObj = payload["rubric"] as? [String: Any] ?? [:]
        let totalScore = (rubricObj["total"] as? NSNumber)?.doubleValue ?? 3.0
        let deductions = rubricObj["deductions"] as? String ?? "无特殊扣分"
        let criteriaArr = rubricObj["criteria"] as? [[String: Any]] ?? []

        var localCriteria: [(index: Int, point: String, score: Double)] = []
        var criteriaStr = ""
        for (i, c) in criteriaArr.enumerated() {
            let p = c["point"] as? String ?? "得分点 \(i + 1)"
            let s = (c["score"] as? NSNumber)?.doubleValue ?? 1.0
            localCriteria.append((i, p, s))
            criteriaStr += "[\(i)] \(p) (满分 \(s)分)\n"
        }

        let systemPrompt = """
        \(settings.globalConstraint)

        【极简改题硬规则】
        本题满分：\(totalScore) 分
        扣分要求：\(deductions)

        采分项：
        \(criteriaStr)

        【防误判铁律】
        1. 只要学生作答语义覆盖采分点核心关键词（同义词/近义表达算对），该项即给满分，严禁因“不够书面语”扣掉踩分点得分；
        2. 错别字、漏格式、漏条件只在 deduct 字段按扣分规则扣一次，严禁在 items 里重复扣分；
        3. deduct 仅用于“字数不足/泄露真实姓名/漏写格式”等全局额外扣分；已在 items 中扣过分的错答，deduct 必须为 0。

        【题目与参考标答】
        科目：\(subject)
        题干：\(stem)
        参考标答：\(standardAnswer)

        【只输出以下极简单层JSON，严禁输出任何多余废话或Markdown】
        {
          "items": [
            { "i": 0, "g": 1.0, "c": "10字内简评" }
          ],
          "deduct": 0.0,
          "dReason": "扣分原因，无则留空",
          "fb": "1句25字内提分建议"
        }
        """

        let userPrompt = "【学生作答】\n\(userAnswer)"
        var reqBody: [String: Any] = [
            "model": modelName,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ],
            "temperature": 0.1,
            "max_tokens": 400
        ]
        if settings.gradeDisableThinking {
            reqBody["thinking"] = ["type": "disabled"]
        }

        do {
            let endpoint = normalizeChatEndpoint(baseUrl)
            var (code, respData) = try await postJSON(endpoint: endpoint, apiKey: apiKey, body: reqBody, timeout: 25)
            if code == 400 && reqBody["thinking"] != nil {
                reqBody.removeValue(forKey: "thinking")
                (code, respData) = try await postJSON(endpoint: endpoint, apiKey: apiKey, body: reqBody, timeout: 25)
            }

            let respText = String(data: respData, encoding: .utf8) ?? ""
            guard (200...299).contains(code) else {
                let errMsg: String
                switch code {
                case 401: errMsg = "API Key 无效或未授权，请检查密钥是否正确。"
                case 429: errMsg = "请求频率过高或账户额度不足。"
                case 404: errMsg = "模型接口不存在，请核对 Base URL 与模型名称。"
                default: errMsg = "接口请求失败 (HTTP \(code)): \(respText.prefix(160))"
                }
                return GradeOutcome(ok: false, error: errMsg)
            }

            guard let respObj = (try? JSONSerialization.jsonObject(with: respData)) as? [String: Any],
                  let choices = respObj["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let message = first["message"] as? [String: Any],
                  let rawContent = message["content"] as? String else {
                return GradeOutcome(ok: false, error: "模型未返回有效结果")
            }

            let cleaned = cleanLlmJsonOutput(rawContent)
            guard let gradeData = cleaned.data(using: .utf8),
                  let gradeObj = (try? JSONSerialization.jsonObject(with: gradeData)) as? [String: Any] else {
                return GradeOutcome(ok: false, error: "模型 JSON 输出解析失败")
            }

            let deduct = max(0.0, (gradeObj["deduct"] as? NSNumber)?.doubleValue ?? 0.0)
            let dReason = gradeObj["dReason"] as? String ?? ""
            let fb = gradeObj["fb"] as? String ?? "批改完成"

            var breakdownList: [BreakdownPoint] = []
            var rawSum = 0.0

            if let itemsArr = gradeObj["items"] as? [[String: Any]] {
                var itemsMap: [Int: (Double, String)] = [:]
                for item in itemsArr {
                    if let idx = (item["i"] as? NSNumber)?.intValue {
                        let got = (item["g"] as? NSNumber)?.doubleValue ?? 0.0
                        let c = item["c"] as? String ?? ""
                        itemsMap[idx] = (got, c)
                    }
                }
                for cItem in localCriteria {
                    let match = itemsMap[cItem.index] ?? (0.0, "未作答或未踩中要点")
                    let clampedGot = min(max(0.0, match.0), cItem.score)
                    rawSum += clampedGot
                    breakdownList.append(BreakdownPoint(point: cItem.point, got: clampedGot, max: cItem.score, comment: match.1))
                }
            } else if let bArr = gradeObj["breakdown"] as? [[String: Any]] {
                for b in bArr {
                    let maxVal = (b["max"] as? NSNumber)?.doubleValue ?? 1.0
                    let gotVal = min(max(0.0, (b["got"] as? NSNumber)?.doubleValue ?? 0.0), maxVal)
                    rawSum += gotVal
                    breakdownList.append(
                        BreakdownPoint(
                            point: b["point"] as? String ?? "得分点",
                            got: gotVal,
                            max: maxVal,
                            comment: b["comment"] as? String ?? ""
                        )
                    )
                }
            }

            let finalScore = min(max(0.0, rawSum - deduct), totalScore)
            let finalFeedback = (!dReason.isEmpty && deduct > 0 && rawSum > 0)
                ? "\(fb) (扣分说明：\(dReason)，-\(deduct) 分)"
                : fb

            let usageObj = respObj["usage"] as? [String: Any]
            let pTokens = (usageObj?["prompt_tokens"] as? NSNumber)?.intValue
                ?? max(100, Int(Double(systemPrompt.count + userPrompt.count) / 1.5))
            let cTokens = (usageObj?["completion_tokens"] as? NSNumber)?.intValue
                ?? max(50, Int(Double(cleaned.count) / 1.5))
            let costYuan = ModelPricing.estimateCostYuan(modelId: modelName, promptTokens: pTokens, completionTokens: cTokens)
            let snippet = stem.count > 18 ? String(stem.prefix(18)) + "..." : stem
            let locLabel = !chapter.isEmpty ? "\(chapter) · \(snippet)" : (!qId.isEmpty ? "\(qId) · \(snippet)" : (snippet.isEmpty ? "主观题" : snippet))

            await MainActor.run {
                SparkStorage.shared.recordTokenUsage(
                    subject: subject,
                    qId: qId,
                    locationLabel: locLabel,
                    actionType: "AI批改",
                    modelId: modelName,
                    promptTokens: pTokens,
                    completionTokens: cTokens,
                    estimatedCostYuan: costYuan
                )
            }

            return GradeOutcome(ok: true, score: finalScore, maxScore: totalScore, breakdown: breakdownList, feedback: finalFeedback)
        } catch {
            return GradeOutcome(ok: false, error: "AI 批改网络异常：\(error.localizedDescription)")
        }
    }

    public static func generateVariant(
        settings: AiSettings,
        payloadJson: String,
        onStreamChunk: @escaping @Sendable (_ chunk: String, _ accumulated: String) -> Void
    ) async -> VariantOutcome {
        let apiKey = settings.effectiveGenerateApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseUrl = settings.effectiveGenerateBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = settings.generateModelName.trimmingCharacters(in: .whitespacesAndNewlines)

        if apiKey.isEmpty {
            return VariantOutcome(ok: false, error: "请先在「控制中心 → AI 设置」中配置出题通道 API Key")
        }
        guard let payloadData = payloadJson.data(using: .utf8),
              let payload = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any] else {
            return VariantOutcome(ok: false, error: "变式题请求参数无效")
        }

        let subject = payload["subject"] as? String ?? "数学"
        let sourceQId = payload["sourceQId"] as? String ?? ""
        let chapter = payload["chapter"] as? String ?? "综合考点"
        let type = payload["type"] as? String ?? "单选"
        let difficulty = payload["difficulty"] as? String ?? "同难度"
        let stem = payload["stem"] as? String ?? ""
        let answer = payload["answer"] as? String ?? ""
        let analysis = payload["analysis"] as? String ?? ""
        let optionsData = try? JSONSerialization.data(withJSONObject: payload["options"] ?? [])
        let optionsStr = optionsData.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"

        let systemPrompt = """
        \(settings.globalConstraint)

        【命题专家角色与任务】
        你是一名国家级高考与中职升学命题组资深专家。请根据给定原题生成一道同考点、同题型的高质量变式题（难度要求：\(difficulty)）。
        原题信息：科目 \(subject)，章节 \(chapter)，题型 \(type)，原题干：\(stem)，原选项：\(optionsStr)，原答案：\(answer)，原解析：\(analysis)。
        只输出严格合法的单层 JSON：
        {
          "verify_steps": "内部先算后编验算步骤与解的唯一性校验",
          "id": "variant_\(sourceQId)_\(Int(Date().timeIntervalSince1970))",
          "chapter": "\(chapter)",
          "type": "\(type)",
          "difficulty": "\(difficulty)",
          "stem": "变式题干内容（公式用 $...$ 包裹）",
          "options": ["A. ...", "B. ...", "C. ...", "D. ..."],
          "answer": "A",
          "analysis": "详细解析步骤",
          "rubricType": "choice",
          "rubric": { "total": 5.0, "criteria": [], "deductions": "" }
        }
        """

        let endpoint = normalizeChatEndpoint(baseUrl)
        guard let url = URL(string: endpoint) else {
            return VariantOutcome(ok: false, error: "出题接口地址无效")
        }

        let reqBody: [String: Any] = [
            "model": modelName,
            "stream": true,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": "请立即生成同考点变式题（难度：\(difficulty)）：\(stem)"]
            ],
            "temperature": settings.generateTemperature,
            "max_tokens": 1200,
            "stream_options": ["include_usage": true]
        ]

        var request = URLRequest(url: url, timeoutInterval: 65)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try? JSONSerialization.data(withJSONObject: reqBody)

        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(code) else {
                return VariantOutcome(ok: false, error: "出题通道请求失败 (HTTP \(code))")
            }

            var accumulated = ""
            var lastEmit = Date.distantPast
            var streamPTokens = 0
            var streamCTokens = 0

            for try await line in bytes.lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.hasPrefix("data:") else { continue }
                let content = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
                if content == "[DONE]" { break }
                guard let data = content.data(using: .utf8),
                      let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }

                if let usage = json["usage"] as? [String: Any] {
                    if let pt = (usage["prompt_tokens"] as? NSNumber)?.intValue, pt > 0 { streamPTokens = pt }
                    if let ct = (usage["completion_tokens"] as? NSNumber)?.intValue, ct > 0 { streamCTokens = ct }
                }
                if let choices = json["choices"] as? [[String: Any]], let first = choices.first {
                    let delta = first["delta"] as? [String: Any]
                    let chunk = (delta?["content"] as? String) ?? (first["text"] as? String) ?? ""
                    if !chunk.isEmpty {
                        accumulated += chunk
                        let now = Date()
                        if now.timeIntervalSince(lastEmit) >= 0.12 {
                            lastEmit = now
                            onStreamChunk(chunk, accumulated)
                        }
                    }
                }
            }
            onStreamChunk("", accumulated)

            let cleaned = cleanLlmJsonOutput(accumulated)
            guard let qData = cleaned.data(using: .utf8),
                  var qObj = (try? JSONSerialization.jsonObject(with: qData)) as? [String: Any] else {
                return VariantOutcome(ok: false, error: "变式题 JSON 解析失败")
            }
            if (qObj["id"] as? String ?? "").isEmpty {
                qObj["id"] = "variant_\(sourceQId)_\(Int(Date().timeIntervalSince1970))"
            }
            if qObj["chapter"] == nil { qObj["chapter"] = chapter }
            if qObj["type"] == nil { qObj["type"] = type }
            if qObj["difficulty"] == nil { qObj["difficulty"] = difficulty }

            let finalPT = streamPTokens > 0 ? streamPTokens : max(150, Int(Double(systemPrompt.count + stem.count) / 1.5))
            let finalCT = streamCTokens > 0 ? streamCTokens : max(80, Int(Double(accumulated.count) / 1.5))
            let cost = ModelPricing.estimateCostYuan(modelId: modelName, promptTokens: finalPT, completionTokens: finalCT)
            let vStem = qObj["stem"] as? String ?? ""
            let snippet = vStem.count > 18 ? String(vStem.prefix(18)) + "..." : vStem
            let loc = !chapter.isEmpty ? "\(chapter) · \(snippet)" : "变式题 · \(snippet)"

            await MainActor.run {
                SparkStorage.shared.recordTokenUsage(
                    subject: subject,
                    qId: sourceQId,
                    locationLabel: loc,
                    actionType: "AI变式",
                    modelId: modelName,
                    promptTokens: finalPT,
                    completionTokens: finalCT,
                    estimatedCostYuan: cost
                )
            }

            // 1秒极简防错快检
            var checkValid = true
            var checkReason = ""
            let checkPayload: [String: Any] = [
                "stem": qObj["stem"] ?? "",
                "options": qObj["options"] ?? [],
                "answer": qObj["answer"] ?? ""
            ]
            if let cpData = try? JSONSerialization.data(withJSONObject: checkPayload),
               let cpStr = String(data: cpData, encoding: .utf8) {
                let checkBody: [String: Any] = [
                    "model": modelName,
                    "stream": false,
                    "temperature": 0.1,
                    "max_tokens": 120,
                    "messages": [
                        ["role": "system", "content": "仅核查这道题自身：条件是否矛盾、选项有无重复、answer 是否算对。只输出 JSON：{\"valid\":true,\"reason\":\"\"} 或 {\"valid\":false,\"reason\":\"不超过15字\"}"],
                        ["role": "user", "content": cpStr]
                    ]
                ]
                if let (cCode, cData) = try? await postJSON(endpoint: endpoint, apiKey: apiKey, body: checkBody, timeout: 6),
                   (200...299).contains(cCode),
                   let cResp = (try? JSONSerialization.jsonObject(with: cData)) as? [String: Any],
                   let cChoices = cResp["choices"] as? [[String: Any]],
                   let cText = (cChoices.first?["message"] as? [String: Any])?["content"] as? String,
                   let cParsedData = cleanLlmJsonOutput(cText).data(using: .utf8),
                   let cParsed = (try? JSONSerialization.jsonObject(with: cParsedData)) as? [String: Any] {
                    checkValid = (cParsed["valid"] as? Bool) ?? true
                    checkReason = (cParsed["reason"] as? String) ?? ""
                }
            }

            let outData = try JSONSerialization.data(withJSONObject: qObj)
            let outStr = String(data: outData, encoding: .utf8) ?? "{}"
            return VariantOutcome(ok: true, questionJSONString: outStr, checkValid: checkValid, checkReason: checkReason)
        } catch {
            return VariantOutcome(ok: false, error: "变式题流式请求异常：\(error.localizedDescription)")
        }
    }

    public static func fetchModels(baseUrl: String, apiKey: String) async -> [String] {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty, let url = URL(string: normalizeModelsEndpoint(baseUrl)) else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let arr = obj["data"] as? [[String: Any]] else { return [] }
            return arr.compactMap { $0["id"] as? String }.sorted()
        } catch {
            return []
        }
    }

    public static func runPingTest(baseUrl: String, apiKey: String, model: String) async -> PingTestResult {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanKey.isEmpty {
            return PingTestResult(ok: false, latencyMs: 0, message: "请先填写 API Key")
        }
        if cleanKey.contains("*") || cleanKey.contains("...") {
            return PingTestResult(ok: false, latencyMs: 0, message: "检测到掩码字符 (*)，请复制完整 Key")
        }
        let start = Date()
        let body: [String: Any] = [
            "model": cleanModel,
            "messages": [["role": "user", "content": "只回复OK"]],
            "max_tokens": 10,
            "temperature": 0.1
        ]
        do {
            let (code, data) = try await postJSON(endpoint: normalizeChatEndpoint(baseUrl), apiKey: cleanKey, body: body, timeout: 15)
            let ms = Int(Date().timeIntervalSince(start).rounded() * 1000)
            if (200...299).contains(code) {
                return PingTestResult(ok: true, latencyMs: ms, message: "连通成功 (HTTP \(code) · \(ms) ms)")
            }
            let txt = String(data: data, encoding: .utf8) ?? ""
            return PingTestResult(ok: false, latencyMs: ms, message: "HTTP \(code): \(txt.prefix(120))")
        } catch {
            let ms = Int(Date().timeIntervalSince(start).rounded() * 1000)
            return PingTestResult(ok: false, latencyMs: ms, message: "连接失败：\(error.localizedDescription)")
        }
    }

    public static func analyzeImageWithVisionLLM(
        settings: AiSettings,
        imageData: Data,
        prompt: String = "请识别图片中的题目或手写公式，保留原始题干结构并用 $...$ 包裹数学 LaTeX 公式，同时给出简要解题思路。"
    ) async -> Result<String, Error> {
        let apiKey = settings.gradeApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            return .failure(NSError(domain: "SparkAI", code: -2, userInfo: [NSLocalizedDescriptionKey: "请先配置 AI API Key"]))
        }
        let base64 = imageData.base64EncodedString()
        let modelName = settings.gradeModelName.contains("vl") ? settings.gradeModelName : "qwen-vl-plus"
        let body: [String: Any] = [
            "model": modelName,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url", "image_url": ["url": "data:image/png;base64,\(base64)"]]
                    ]
                ]
            ],
            "max_tokens": 900
        ]
        do {
            let (code, data) = try await postJSON(endpoint: normalizeChatEndpoint(settings.gradeBaseUrl), apiKey: apiKey, body: body, timeout: 35)
            guard (200...299).contains(code),
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let content = (choices.first?["message"] as? [String: Any])?["content"] as? String else {
                let errTxt = String(data: data, encoding: .utf8) ?? "HTTP \(code)"
                return .failure(NSError(domain: "SparkAI", code: code, userInfo: [NSLocalizedDescriptionKey: "视觉模型识别失败：\(errTxt.prefix(140))"]))
            }
            return .success(content)
        } catch {
            return .failure(error)
        }
    }
}
