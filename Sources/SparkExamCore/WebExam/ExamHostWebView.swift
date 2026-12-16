import Foundation
import SwiftUI
import WebKit

#if os(macOS)
import AppKit
typealias PlatformViewRepresentable = NSViewRepresentable
#elseif os(iOS)
import UIKit
typealias PlatformViewRepresentable = UIViewRepresentable
#endif

@MainActor
@Observable
public final class ExamHostController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    public weak var webView: WKWebView?
    public var currentTitle: String = ""
    public var isLoading: Bool = true
    public var activeAiTasks: Int = 0
    public var pendingJumpQId: String?
    public var onOpenScratchpad: ((String) -> Void)?

    private static let shimScriptSource = """
    (function() {
        if (window.ExamHost && window.ExamHost.__isAppleNative) return;
        const post = function(method, args) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.examHost) {
                    window.webkit.messageHandlers.examHost.postMessage({
                        method: method,
                        args: Array.prototype.slice.call(args || [])
                    });
                }
            } catch (e) {
                console.warn('ExamHost Apple bridge error:', e);
            }
        };
        window.ExamHost = {
            __isAppleNative: true,
            reportStudy: function(jsonStr) { post('reportStudy', [jsonStr]); },
            reportWrong: function(jsonStr) { post('reportWrong', [jsonStr]); },
            toggleStar: function(jsonStr) { post('toggleStar', [jsonStr]); },
            reportScore: function(jsonStr) { post('reportScore', [jsonStr]); },
            gradeSubjective: function(requestId, payloadJson) { post('gradeSubjective', [requestId, payloadJson]); },
            generateVariant: function(requestId, payloadJson) { post('generateVariant', [requestId, payloadJson]); },
            speak: function(text, lang) { post('speak', [text, lang || 'auto']); },
            stopSpeak: function() { post('stopSpeak', []); },
            openScratchpad: function(qId) { post('openScratchpad', [qId || '']); }
        };
    })();
    """

    public static func makeConfiguration(handler: ExamHostController) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        let contentController = WKUserContentController()
        let script = WKUserScript(
            source: shimScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(script)
        contentController.add(handler, name: "examHost")
        config.userContentController = contentController
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        return config
    }

    public func load(url: URL, isDark: Bool) {
        guard let webView else { return }
        isLoading = true
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.sendTheme(isDark: isDark)
        }
    }

    public func sendTheme(isDark: Bool) {
        let theme = isDark ? "dark" : "light"
        evalJS("window.onExamCommand && window.onExamCommand({ type: 'setTheme', theme: '\(theme)' });")
    }

    public func jumpTo(qId: String) {
        let escaped = jsonQuoted(qId)
        evalJS("window.onExamCommand && window.onExamCommand({ type: 'jumpTo', qId: \(escaped) });")
    }

    private func evalJS(_ js: String) {
        webView?.evaluateJavaScript(js, completionHandler: nil)
    }

    private func jsonQuoted(_ string: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [string]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 2 else {
            return "\"\""
        }
        return String(arr.dropFirst().dropLast())
    }

    // MARK: - WKNavigationDelegate

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentTitle = webView.title ?? ""
        if let qId = pendingJumpQId {
            pendingJumpQId = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                self?.jumpTo(qId: qId)
            }
        }
    }

    // MARK: - WKScriptMessageHandler

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "examHost",
              let body = message.body as? [String: Any],
              let method = body["method"] as? String else { return }
        let args = body["args"] as? [Any] ?? []
        let arg0 = args.first as? String ?? ""
        let arg1 = args.count > 1 ? (args[1] as? String ?? "") : ""

        switch method {
        case "reportStudy":
            SparkStorage.shared.checkInToday()

        case "reportWrong":
            if let data = arg0.data(using: .utf8),
               let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                SparkStorage.shared.upsertWrongNote(
                    subject: obj["subject"] as? String ?? "语文",
                    qId: obj["qId"] as? String ?? "",
                    chapter: obj["chapter"] as? String ?? "错题",
                    stem: obj["stem"] as? String ?? "",
                    myAns: obj["myAns"] as? String ?? "",
                    rightAns: obj["rightAns"] as? String ?? "",
                    analysis: obj["analysis"] as? String ?? ""
                )
            }

        case "toggleStar":
            if let data = arg0.data(using: .utf8),
               let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                SparkStorage.shared.toggleStarNote(
                    subject: obj["subject"] as? String ?? "语文",
                    qId: obj["qId"] as? String ?? "",
                    title: obj["title"] as? String ?? "重点题目",
                    content: obj["content"] as? String ?? "",
                    isStarred: obj["isStarred"] as? Bool ?? true,
                    tags: obj["tags"] as? [String] ?? []
                )
            }

        case "reportScore":
            if let data = arg0.data(using: .utf8),
               let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                let subject = obj["subject"] as? String ?? "语文"
                let score = (obj["score"] as? NSNumber)?.doubleValue ?? 0
                let total = (obj["totalScore"] as? NSNumber)?.doubleValue ?? 150
                SparkStorage.shared.updateScore(subject: subject, score: score)
                SparkStorage.shared.showToast("模考完成！\(subject) 得分：\(Int(score)) / \(Int(total)) 分")
            }

        case "gradeSubjective":
            handleGradeSubjective(requestId: arg0, payloadJson: arg1)

        case "generateVariant":
            handleGenerateVariant(requestId: arg0, payloadJson: arg1)

        case "speak":
            AppleSpeechService.shared.speak(text: arg0, lang: arg1.isEmpty ? "auto" : arg1)

        case "stopSpeak":
            AppleSpeechService.shared.stop()

        case "openScratchpad":
            onOpenScratchpad?(arg0)

        default:
            break
        }
    }

    private func handleGradeSubjective(requestId: String, payloadJson: String) {
        activeAiTasks += 1
        let settings = SparkStorage.shared.aiSettings
        let qId: String = {
            guard let data = payloadJson.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return "" }
            return obj["qId"] as? String ?? ""
        }()

        Task {
            let outcome = await AiGradingService.gradeSubjective(settings: settings, payloadJson: payloadJson)
            await MainActor.run {
                self.activeAiTasks = max(0, self.activeAiTasks - 1)
                let reqQ = self.jsonQuoted(requestId)
                let qidQ = self.jsonQuoted(qId)
                if outcome.ok,
                   let resData = try? JSONSerialization.data(withJSONObject: outcome.toResultDictionary()),
                   let resStr = String(data: resData, encoding: .utf8) {
                    self.evalJS("window.onExamCommand && window.onExamCommand({ type: 'gradeResult', requestId: \(reqQ), qId: \(qidQ), ok: true, result: \(resStr) });")
                } else {
                    let errQ = self.jsonQuoted(outcome.error ?? "AI 批改失败")
                    self.evalJS("window.onExamCommand && window.onExamCommand({ type: 'gradeResult', requestId: \(reqQ), qId: \(qidQ), ok: false, error: \(errQ) });")
                }
            }
        }
    }

    private func handleGenerateVariant(requestId: String, payloadJson: String) {
        activeAiTasks += 1
        let settings = SparkStorage.shared.aiSettings

        Task {
            let outcome = await AiGradingService.generateVariant(settings: settings, payloadJson: payloadJson) { [weak self] chunk, accumulated in
                Task { @MainActor in
                    guard let self else { return }
                    let reqQ = self.jsonQuoted(requestId)
                    let cQ = self.jsonQuoted(chunk)
                    let aQ = self.jsonQuoted(accumulated)
                    self.evalJS("window.onExamCommand && window.onExamCommand({ type: 'variantStream', requestId: \(reqQ), chunkText: \(cQ), accumulatedText: \(aQ) });")
                }
            }

            await MainActor.run {
                self.activeAiTasks = max(0, self.activeAiTasks - 1)
                let reqQ = self.jsonQuoted(requestId)
                if outcome.ok, let qStr = outcome.questionJSONString {
                    let checkDict: [String: Any] = ["valid": outcome.checkValid, "reason": outcome.checkReason]
                    let checkData = (try? JSONSerialization.data(withJSONObject: checkDict)) ?? Data("{}".utf8)
                    let checkStr = String(data: checkData, encoding: .utf8) ?? "{}"
                    self.evalJS("window.onExamCommand && window.onExamCommand({ type: 'variantResult', requestId: \(reqQ), ok: true, question: \(qStr), check: \(checkStr) });")
                } else {
                    let errQ = self.jsonQuoted(outcome.error ?? "变式题生成失败")
                    self.evalJS("window.onExamCommand && window.onExamCommand({ type: 'variantResult', requestId: \(reqQ), ok: false, error: \(errQ) });")
                }
            }
        }
    }
}

public struct ExamHostWebView: PlatformViewRepresentable {
    public let url: URL
    public let controller: ExamHostController
    public let isDark: Bool

    public init(url: URL, controller: ExamHostController, isDark: Bool) {
        self.url = url
        self.controller = controller
        self.isDark = isDark
    }

    #if os(macOS)
    public func makeNSView(context: Context) -> WKWebView {
        let config = ExamHostController.makeConfiguration(handler: controller)
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = controller
        controller.webView = webView
        controller.load(url: url, isDark: isDark)
        return webView
    }

    public func updateNSView(_ nsView: WKWebView, context: Context) {
        controller.sendTheme(isDark: isDark)
    }
    #elseif os(iOS)
    public func makeUIView(context: Context) -> WKWebView {
        let config = ExamHostController.makeConfiguration(handler: controller)
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = controller
        controller.webView = webView
        controller.load(url: url, isDark: isDark)
        return webView
    }

    public func updateUIView(_ uiView: WKWebView, context: Context) {
        controller.sendTheme(isDark: isDark)
    }
    #endif
}
