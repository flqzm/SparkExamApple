import SwiftUI

#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

public struct AdviceTabView: View {
    @State private var storage = SparkStorage.shared

    private let scannerPromptText = """
    你是一位精通《薪火备考》全学科题库标准的教学命题专家。请严格识别扫描件中的全部试题，提取题干、选项、标准答案与采分点，数学公式必须使用成对 $...$ 包裹，并按 JSON 结构化输出以便一键导入《薪火备考》HTML 题库与 PaperKit 错题本。
    """

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SparkBadgeIcon(systemName: "lightbulb.max.fill", color: storage.accentColor, size: 32)
                            Text("薪火备考 · 全科提分策略")
                                .font(.title2.bold())
                        }
                        Text("结合高职高考考纲要求与 Apple 原生工具链，高效完成每日闭环训练。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                adviceBlock(
                    icon: "character.book.closed",
                    color: .red,
                    title: "语文：基础积累 + 实用文模板 + AI 采分点批改",
                    bullets: [
                        "每天利用碎片时间在题库刷一组文言实词/虚词与病句辨析。",
                        "主观简答题与实用文写作提交给 qwen3.7-flash，按采分点即时查漏补缺。",
                        "错题自动进入「原生笔记 → 错题本」，考前集中重做。"
                    ]
                )

                adviceBlock(
                    icon: "function",
                    color: .blue,
                    title: "数学：PaperKit 演草 + 本地换数变式 + AI 1秒快检",
                    bullets: [
                        "做大题时直接打开右侧「PaperKit 草稿纸」书写推导过程，支持 Math Notes 即时算式验算。",
                        "遇到薄弱题型可使用 HTML 题库内置参数化换数变式，或调用 AI 变式流式生成同考点新题。",
                        "纸质试卷不会做的题可直接拍照/截图进入「Apple Vision 跨图识字」提取题干。"
                    ]
                )

                adviceBlock(
                    icon: "a.book.closed",
                    color: .purple,
                    title: "英语：考纲高频词 + 原生系统语音精听",
                    bullets: [
                        "利用 Apple AVFoundation 原生增强音色朗读英文题干与范文，在控制中心自由调整 0.6x~1.6x 语速。",
                        "重点语法和书面表达长难句星标收藏后统一复盘。"
                    ]
                )

                SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SparkBadgeIcon(systemName: "doc.on.clipboard", color: storage.accentColor)
                            Text("扫描件转题库提示词快捷模板")
                                .font(.headline)
                            Spacer()
                            Button {
                                copyToClipboard(scannerPromptText)
                                storage.showToast("已复制扫描件转题库提示词")
                            } label: {
                                Label("一键复制", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        Text(scannerPromptText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(24)
            .padding(.bottom, 86)
        }
    }

    private func adviceBlock(icon: String, color: Color, title: String, bullets: [String]) -> some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SparkBadgeIcon(systemName: icon, color: color)
                    Text(title)
                        .font(.headline)
                }
                ForEach(bullets, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(color)
                            .padding(.top, 3)
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif os(iOS)
        UIPasteboard.general.string = text
        #endif
    }
}
