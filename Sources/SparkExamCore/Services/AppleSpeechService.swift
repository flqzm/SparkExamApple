import Foundation
import AVFoundation
import Observation

@MainActor
@Observable
public final class AppleSpeechService: NSObject, AVSpeechSynthesizerDelegate {
    public static let shared = AppleSpeechService()

    public var isSpeaking: Bool = false
    private let synthesizer = AVSpeechSynthesizer()

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(text: String, lang: String = "auto") {
        let prefs = SparkStorage.shared.ttsPreferences
        let cleaned = normalizeSpeechText(text, normalizeMath: prefs.normalizeMathSymbols)
        guard !cleaned.isEmpty else { return }

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        let targetLang: String
        if lang == "auto" {
            let hasChinese = cleaned.unicodeScalars.contains { scalar in
                (0x4E00...0x9FFF).contains(scalar.value)
            }
            targetLang = hasChinese ? "zh-CN" : prefs.englishAccent
        } else {
            targetLang = lang
        }

        if let voice = bestVoice(for: targetLang) {
            utterance.voice = voice
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: targetLang)
        }

        // Map 0.6...1.6 user speed to Apple AVSpeechUtterance rate
        let mappedRate = AVSpeechUtteranceDefaultSpeechRate * prefs.speechRate
        utterance.rate = min(max(mappedRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        utterance.pitchMultiplier = 1.0

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    private func bestVoice(for language: String) -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().hasPrefix(language.prefix(2).lowercased())
        }
        return voices.sorted { lhs, rhs in
            lhs.quality.rawValue > rhs.quality.rawValue
        }.first
    }

    public func normalizeSpeechText(_ text: String, normalizeMath: Bool) -> String {
        var result = text
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if normalizeMath {
            let replacements: [(String, String)] = [
                ("+", " 加 "),
                ("-", " 减 "),
                ("×", " 乘 "),
                ("÷", " 除以 "),
                ("=", " 等于 "),
                ("≤", " 小于等于 "),
                ("≥", " 大于等于 "),
                ("≠", " 不等于 "),
                ("√", " 根号 "),
                ("π", " 派 "),
                ("Δ", " 德尔塔 "),
                ("∠", " 角 ")
            ]
            for (k, v) in replacements {
                result = result.replacingOccurrences(of: k, with: v)
            }
        }
        return result
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
        }
    }
}
