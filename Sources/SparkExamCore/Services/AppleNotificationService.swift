import Foundation
import UserNotifications

@MainActor
public enum AppleNotificationService {
    private static var isRunningInAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    public static func scheduleDailyReminder(hour: Int, minute: Int, enabled: Bool) async -> String {
        guard isRunningInAppBundle else {
            return enabled ? "已保存每日 \(String(format: "%02d:%02d", hour, minute)) 提醒设置（打包为 .app 后自动启用系统通知）" : "已关闭每日提醒"
        }

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["spark_daily_reminder"])

        guard enabled else {
            return "已关闭每日学习提醒"
        }

        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard granted else {
                return "请在系统设置中允许「薪火备考」发送通知"
            }

            let content = UNMutableNotificationContent()
            content.title = "薪火备考 · 每日自律打卡"
            content.body = "今天的语数英刷题或 PaperKit 错题复盘还没完成，花 15 分钟保持连胜记录吧！"
            content.sound = .default

            var comps = DateComponents()
            comps.hour = hour
            comps.minute = minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            let req = UNNotificationRequest(identifier: "spark_daily_reminder", content: content, trigger: trigger)
            try await center.add(req)
            return "已开启每日 \(String(format: "%02d:%02d", hour, minute)) 系统通知提醒"
        } catch {
            return "通知调度失败：\(error.localizedDescription)"
        }
    }

    public static func sendTestNotification() async -> String {
        guard isRunningInAppBundle else {
            return "当前为命令行调试模式，请通过打包后的 .app 验证系统通知"
        }
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else { return "通知权限未授权" }
            let content = UNMutableNotificationContent()
            content.title = "薪火备考通知测试"
            content.body = "Apple 原生通知通道工作正常，每日打卡提醒准时送达。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.5, repeats: false)
            let req = UNNotificationRequest(identifier: "spark_test_\(UUID().uuidString)", content: content, trigger: trigger)
            try await center.add(req)
            return "测试通知已发出（1.5 秒后到达）"
        } catch {
            return "发送测试通知失败：\(error.localizedDescription)"
        }
    }
}
