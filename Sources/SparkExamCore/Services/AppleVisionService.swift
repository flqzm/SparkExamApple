import Foundation
import Vision
import VisionKit
import CoreGraphics

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

public struct RecognizedTextResult: Sendable {
    public var fullText: String
    public var mathEvaluation: String?
    public var lineCount: Int
}

public enum AppleVisionService {
    /// 使用 Apple 原生 Vision (VNRecognizeTextRequest) 进行中英混排高精度离线文字与公式识别
    public static func recognizeText(from cgImage: CGImage) async throws -> RecognizedTextResult {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { req, err in
                if let err {
                    continuation.resume(throwing: err)
                    return
                }
                let observations = req.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let joined = lines.joined(separator: "\n")
                let mathEval = evaluateMathExpressions(in: joined)
                continuation.resume(returning: RecognizedTextResult(
                    fullText: joined,
                    mathEvaluation: mathEval,
                    lineCount: lines.count
                ))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    #if os(macOS)
    public static func recognizeText(from nsImage: NSImage) async throws -> RecognizedTextResult {
        guard let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw NSError(domain: "SparkVision", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法转换图片位图数据"])
        }
        return try await recognizeText(from: cgImage)
    }

    @MainActor
    public static func analyzeLiveText(image: NSImage) async throws -> ImageAnalysis {
        let analyzer = ImageAnalyzer()
        var config = ImageAnalyzer.Configuration([.text, .machineReadableCode])
        config.locales = ["zh-Hans", "en-US"]
        return try await analyzer.analyze(image, orientation: .up, configuration: config)
    }
    #elseif os(iOS)
    public static func recognizeText(from uiImage: UIImage) async throws -> RecognizedTextResult {
        guard let cgImage = uiImage.cgImage else {
            throw NSError(domain: "SparkVision", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法转换图片位图数据"])
        }
        return try await recognizeText(from: cgImage)
    }

    @MainActor
    public static func analyzeLiveText(image: UIImage) async throws -> ImageAnalysis {
        let analyzer = ImageAnalyzer()
        var config = ImageAnalyzer.Configuration([.text, .machineReadableCode])
        config.locales = ["zh-Hans", "en-US"]
        return try await analyzer.analyze(image, orientation: .up, configuration: config)
    }
    #endif

    /// Apple Math Notes 风格：对识别出或手动输入的数学等式（如 `125 * 4 + 36 =`）执行本地即时验算
    public static func evaluateMathExpressions(in text: String) -> String? {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var results: [String] = []
        for raw in lines {
            var exprStr = raw
                .replacingOccurrences(of: "×", with: "*")
                .replacingOccurrences(of: "÷", with: "/")
                .replacingOccurrences(of: "（", with: "(")
                .replacingOccurrences(of: "）", with: ")")
                .replacingOccurrences(of: "−", with: "-")

            if exprStr.hasSuffix("=") {
                exprStr.removeLast()
            } else if !exprStr.contains("+") && !exprStr.contains("-") && !exprStr.contains("*") && !exprStr.contains("/") {
                continue
            }

            exprStr = exprStr.trimmingCharacters(in: .whitespacesAndNewlines)
            let allowed = CharacterSet(charactersIn: "0123456789.+-*/() ")
            guard !exprStr.isEmpty,
                  exprStr.unicodeScalars.allSatisfy({ allowed.contains($0) }),
                  exprStr.contains(where: { $0.isNumber }) else {
                continue
            }

            if let value = safeEvaluateArithmetic(exprStr), value.isFinite {
                let formatted = value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(format: "%.4g", value)
                results.append("\(exprStr) = \(formatted)")
            }
        }
        return results.isEmpty ? nil : results.joined(separator: "\n")
    }

    /// 纯 Swift 安全四则运算递归下降求值器，避免残缺 OCR 表达式触发 Obj-C NSException
    public static func safeEvaluateArithmetic(_ expression: String) -> Double? {
        let chars = Array(expression.filter { !$0.isWhitespace })
        var idx = 0

        func parseExpression() -> Double? {
            guard var lhs = parseTerm() else { return nil }
            while idx < chars.count {
                let op = chars[idx]
                guard op == "+" || op == "-" else { break }
                idx += 1
                guard let rhs = parseTerm() else { return nil }
                lhs = op == "+" ? lhs + rhs : lhs - rhs
            }
            return lhs
        }

        func parseTerm() -> Double? {
            guard var lhs = parseFactor() else { return nil }
            while idx < chars.count {
                let op = chars[idx]
                guard op == "*" || op == "/" else { break }
                idx += 1
                guard let rhs = parseFactor() else { return nil }
                if op == "/" {
                    guard rhs != 0 else { return nil }
                    lhs /= rhs
                } else {
                    lhs *= rhs
                }
            }
            return lhs
        }

        func parseFactor() -> Double? {
            guard idx < chars.count else { return nil }
            if chars[idx] == "+" {
                idx += 1
                return parseFactor()
            }
            if chars[idx] == "-" {
                idx += 1
                guard let v = parseFactor() else { return nil }
                return -v
            }
            if chars[idx] == "(" {
                idx += 1
                guard let val = parseExpression(), idx < chars.count, chars[idx] == ")" else { return nil }
                idx += 1
                return val
            }
            let start = idx
            var dotCount = 0
            while idx < chars.count && (chars[idx].isNumber || chars[idx] == ".") {
                if chars[idx] == "." {
                    dotCount += 1
                    if dotCount > 1 { return nil }
                }
                idx += 1
            }
            guard idx > start else { return nil }
            return Double(String(chars[start..<idx]))
        }

        guard let value = parseExpression(), idx == chars.count else { return nil }
        return value
    }
}
