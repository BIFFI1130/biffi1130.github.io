import AVFoundation
import Foundation
import SientaMaintenanceCore
import UserNotifications

/// 日付で期限がある項目を iPhone のローカル通知で知らせる（設定でオンにしたときだけ）。
enum NotificationScheduler {
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func reschedule(for data: MaintenanceData) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard data.settings.notificationsEnabled else { return }

        let calendar = Calendar.current
        for planned in NotificationPlanner().plan(for: data, now: .now) {
            let content = UNMutableNotificationContent()
            content.title = planned.title
            content.body = planned.body
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: planned.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(identifier: planned.id, content: content, trigger: trigger)) { _ in }
        }
    }
}

/// アプリ内の「読み上げテスト」用。
@MainActor
final class Speaker {
    static let shared = Speaker()
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        synthesizer.speak(utterance)
    }
}
