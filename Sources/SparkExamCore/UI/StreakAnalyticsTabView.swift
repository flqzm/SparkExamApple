import SwiftUI

public struct StreakAnalyticsTabView: View {
    @State private var storage = SparkStorage.shared
    @State private var logSubjectFilter = "全部"
    @State private var showClearConfirm = false
    @State private var reminderDate: Date = {
        var comps = DateComponents()
        comps.hour = SparkStorage.shared.streak.reminderHour
        comps.minute = SparkStorage.shared.streak.reminderMinute
        return Calendar.current.date(from: comps) ?? Date()
    }()

    private let subjectFilters = ["全部", "语文", "数学", "英语", "基准测试"]

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                streakOverviewCard
                tokenSummaryCard
                chartsRowSection
                modelBreakdownCard
                questionLogsCard
            }
            .padding(24)
            .padding(.bottom, 86)
        }
        .confirmationDialog("确认清空所有 Token 统计记录？", isPresented: $showClearConfirm) {
            Button("清空记录", role: .destructive) {
                storage.clearTokenUsage()
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var streakOverviewCard: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SparkBadgeIcon(systemName: "calendar.badge.clock", color: storage.accentColor, size: 30)
                    Text("自律打卡与每日通知提醒")
                        .font(.title3.bold())
                    Spacer()
                    Toggle("每日学习提醒", isOn: Binding(
                        get: { storage.streak.reminderEnabled },
                        set: { newValue in
                            storage.streak.reminderEnabled = newValue
                            storage.save()
                            Task {
                                let msg = await AppleNotificationService.scheduleDailyReminder(
                                    hour: storage.streak.reminderHour,
                                    minute: storage.streak.reminderMinute,
                                    enabled: newValue
                                )
                                storage.showToast(msg)
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                }

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("当前连续打卡：\(storage.streak.streakDays) 天")
                            .font(.headline)
                        Text("已完成 \(storage.streak.completedWeeks) 周 · 累计 \(storage.streak.checkedInDates.count) 天")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    DatePicker("提醒时间", selection: $reminderDate, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .onChange(of: reminderDate) { _, newDate in
                            let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                            storage.streak.reminderHour = comps.hour ?? 20
                            storage.streak.reminderMinute = comps.minute ?? 30
                            storage.save()
                            Task {
                                let msg = await AppleNotificationService.scheduleDailyReminder(
                                    hour: storage.streak.reminderHour,
                                    minute: storage.streak.reminderMinute,
                                    enabled: storage.streak.reminderEnabled
                                )
                                storage.showToast(msg)
                            }
                        }

                    Button("立即补卡") {
                        storage.checkInToday()
                        storage.showToast("已完成今日打卡")
                    }
                    .buttonStyle(.borderedProminent)
                }

                // 近14天打卡状态条
                HStack(spacing: 6) {
                    ForEach((0..<14).reversed(), id: \.self) { offset in
                        let dayStr = SparkDateFormatter.dateString(daysAgo: offset)
                        let checked = storage.streak.checkedInDates.contains(dayStr)
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(checked ? storage.accentColor : Color.secondary.opacity(0.16))
                                .frame(height: 24)
                            Text(String(dayStr.suffix(2)))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var totalQuestionsCount: Int {
        storage.modelUsages.reduce(0) { $0 + $1.callCount }
    }

    private var totalPromptTokens: Int {
        storage.modelUsages.reduce(0) { $0 + $1.promptTokens }
    }

    private var totalCompletionTokens: Int {
        storage.modelUsages.reduce(0) { $0 + $1.completionTokens }
    }

    private var totalEstimatedYuan: Double {
        storage.modelUsages.reduce(0) {
            $0 + ModelPricing.estimateCostYuan(modelId: $1.modelId, promptTokens: $1.promptTokens, completionTokens: $1.completionTokens)
        }
    }

    private var tokenSummaryCard: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            #if os(macOS)
            HStack(spacing: 20) {
                statPill(title: "累计 AI 批改/出题", value: "\(totalQuestionsCount) 次", icon: "sparkles", color: storage.accentColor)
                Divider().frame(height: 44)
                statPill(title: "累计消耗 Tokens", value: String(format: "%.2f 万", Double(totalPromptTokens + totalCompletionTokens) / 10_000.0), icon: "cpu", color: .blue)
                Divider().frame(height: 44)
                statPill(title: "参考预估花费", value: String(format: "¥%.4f", totalEstimatedYuan), icon: "yensign.circle", color: .green)
                Spacer()
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("清空统计", systemImage: "trash")
                }
                .buttonStyle(.bordered)
            }
            #else
            VStack(alignment: .leading, spacing: 12) {
                statPill(title: "累计 AI 批改/出题", value: "\(totalQuestionsCount) 次", icon: "sparkles", color: storage.accentColor)
                statPill(title: "累计消耗 Tokens", value: String(format: "%.2f 万", Double(totalPromptTokens + totalCompletionTokens) / 10_000.0), icon: "cpu", color: .blue)
                HStack {
                    statPill(title: "参考预估花费", value: String(format: "¥%.4f", totalEstimatedYuan), icon: "yensign.circle", color: .green)
                    Spacer()
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("清空", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                }
            }
            #endif
        }
    }

    private func statPill(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            SparkBadgeIcon(systemName: icon, color: color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.title3.bold().monospacedDigit())
            }
        }
    }

    private var chartsRowSection: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 16)], spacing: 16) {
            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("各模型 Token 消耗占比", systemImage: "chart.pie.fill")
                        .font(.headline)
                    if storage.modelUsages.isEmpty {
                        Text("暂无调用数据，做题时使用 AI 批改或变式生成后自动记录。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 160)
                    } else {
                        DonutUsageChart(usages: storage.modelUsages)
                            .frame(height: 170)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("近 7 日 Token 消耗走势", systemImage: "chart.xyaxis.line")
                        .font(.headline)
                    SevenDayTrendChart(logs: storage.tokenLogs, accentColor: storage.accentColor)
                        .frame(height: 170)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var modelBreakdownCard: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 10) {
                Text("分模型用量明细")
                    .font(.headline)
                if storage.modelUsages.isEmpty {
                    Text("暂无模型调用记录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(storage.modelUsages) { item in
                        let cost = ModelPricing.estimateCostYuan(modelId: item.modelId, promptTokens: item.promptTokens, completionTokens: item.completionTokens)
                        HStack {
                            Text(item.modelId).font(.subheadline.bold())
                            Spacer()
                            Text("调用 \(item.callCount) 次 · 输入 \(item.promptTokens) / 输出 \(item.completionTokens)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(String(format: "约 ¥%.4f", cost))
                                .font(.subheadline.monospacedDigit().bold())
                                .foregroundStyle(storage.accentColor)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private var filteredLogs: [TokenUsageLogItem] {
        if logSubjectFilter == "全部" { return storage.tokenLogs }
        return storage.tokenLogs.filter { $0.subject == logSubjectFilter }
    }

    private var questionLogsCard: some View {
        SparkSurfaceCard(isGlassEnabled: storage.liquidGlassEnabled) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("单题 Token 消耗流水（最近 300 条）")
                        .font(.headline)
                    Spacer()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    Picker("学科筛选", selection: $logSubjectFilter) {
                        ForEach(subjectFilters, id: \.self) { s in
                            Text(s).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if filteredLogs.isEmpty {
                    Text("暂无符合条件的消耗记录")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredLogs.prefix(30)) { log in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(log.subject) · \(log.locationLabel)")
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Text("\(log.actionType) · \(log.modelId)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("输入 \(log.promptTokens) + 输出 \(log.completionTokens)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(String(format: "¥%.5f", log.estimatedCostYuan))
                                .font(.caption.monospacedDigit().bold())
                        }
                        Divider()
                    }
                }

                Text("Token 数优先取自接口真实返回的 usage 字段；预估金额按各平台官网刊例价估算，未扣除免费额度或代金券。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DonutUsageChart: View {
    let usages: [ModelTokenUsage]
    private let colors: [Color] = [.red, .blue, .green, .purple, .orange, .teal]

    var body: some View {
        let total = max(1, usages.reduce(0) { $0 + $1.totalTokens })
        HStack(spacing: 16) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) * 0.4
                var startAngle = Angle.degrees(-90)
                for (idx, item) in usages.enumerated() {
                    let ratio = Double(item.totalTokens) / Double(total)
                    let sweep = Angle.degrees(ratio * 360)
                    var path = Path()
                    path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: startAngle + sweep, clockwise: false)
                    context.stroke(path, with: .color(colors[idx % colors.count]), style: StrokeStyle(lineWidth: 20, lineCap: .butt))
                    startAngle += sweep
                }
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(usages.enumerated()), id: \.element.id) { idx, item in
                    let pct = Double(item.totalTokens) / Double(total) * 100
                    HStack(spacing: 6) {
                        Circle().fill(colors[idx % colors.count]).frame(width: 8, height: 8)
                        Text(item.modelId).font(.caption).lineLimit(1)
                        Spacer()
                        Text(String(format: "%.1f%%", pct)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct SevenDayTrendChart: View {
    let logs: [TokenUsageLogItem]
    let accentColor: Color

    var body: some View {
        let points: [(String, Int)] = (0..<7).reversed().map { offset in
            let day = SparkDateFormatter.dateString(daysAgo: offset)
            let sum = logs.filter {
                SparkDateFormatter.todayString(date: Date(timeIntervalSince1970: $0.timestamp)) == day
            }.reduce(0) { $0 + $1.totalTokens }
            return (String(day.suffix(5)), sum)
        }
        let maxVal = max(1, points.map(\.1).max() ?? 1)

        VStack(spacing: 6) {
            Canvas { context, size in
                let w = size.width
                let h = size.height - 16
                guard points.count > 1 else { return }
                let stepX = w / CGFloat(points.count - 1)
                var path = Path()
                for (i, pt) in points.enumerated() {
                    let x = CGFloat(i) * stepX
                    let y = h - (CGFloat(pt.1) / CGFloat(maxVal)) * (h - 12)
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(path, with: .color(accentColor), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                for (i, pt) in points.enumerated() {
                    let x = CGFloat(i) * stepX
                    let y = h - (CGFloat(pt.1) / CGFloat(maxVal)) * (h - 12)
                    let dot = CGRect(x: x - 3.5, y: y - 3.5, width: 7, height: 7)
                    context.fill(Path(ellipseIn: dot), with: .color(accentColor))
                }
            }
            HStack {
                ForEach(points, id: \.0) { pt in
                    Text(pt.0).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                    if pt.0 != points.last?.0 { Spacer() }
                }
            }
        }
    }
}
