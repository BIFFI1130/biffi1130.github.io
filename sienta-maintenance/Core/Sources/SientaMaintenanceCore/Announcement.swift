import Foundation

/// 車のスピーカーで読み上げる案内文を作る。
///
/// 運転中に聞く前提なので、短く、数字は読み上げやすい形（「800キロ」など）にする。
public struct AnnouncementBuilder: Sendable {
    public var evaluator: MaintenanceEvaluator
    /// 一度に読み上げる項目数の上限。残りは「ほかにN件あります」とまとめる。
    public var maxItems: Int

    public init(evaluator: MaintenanceEvaluator = MaintenanceEvaluator(), maxItems: Int = 3) {
        self.evaluator = evaluator
        self.maxItems = maxItems
    }

    /// 案内文を返す。知らせることがなく `includeWhenNothingDue` が false なら空文字。
    public func build(for data: MaintenanceData, now: Date, includeWhenNothingDue: Bool = false) -> String {
        let due = evaluator.statuses(for: data, now: now).filter { $0.level >= .soon }
        let stale = staleOdometerSentence(for: data, now: now)

        if due.isEmpty && stale == nil {
            return includeWhenNothingDue
                ? "\(data.vehicle.name)のメンテナンスは、近いうちに必要なものはありません。"
                : ""
        }

        var sentences = ["\(data.vehicle.name)のメンテナンスのお知らせです。"]
        sentences += due.prefix(maxItems).map(Self.sentence(for:))
        if due.count > maxItems {
            sentences.append("ほかに\(due.count - maxItems)件あります。")
        }
        if let stale { sentences.append(stale) }
        return sentences.joined()
    }

    /// 1項目ぶんの文。レベルが soon 以上の項目を想定。
    public static func sentence(for s: ItemStatus) -> String {
        let name = s.item.name
        if s.level == .overdue {
            let daysOver = s.dateLevel == .overdue ? s.daysRemaining.map { -$0 } : nil
            let kmOver = s.kmLevel == .overdue ? s.kmRemaining.map { -$0 } : nil
            switch (daysOver, kmOver) {
            case let (d?, k?): return "\(name)は、時期を\(d)日、目安の距離を\(k)キロ過ぎています。"
            case let (d?, nil): return "\(name)は、時期を\(d)日過ぎています。"
            case let (nil, k?): return "\(name)は、目安の距離を\(k)キロ過ぎています。"
            case (nil, nil): return "\(name)は、時期を過ぎています。"
            }
        }

        let days = s.dateLevel == .soon ? s.daysRemaining : nil
        let km = s.kmLevel == .soon ? s.kmRemaining : nil
        if days == 0 { return "\(name)は、今日が期限です。" }
        switch (days, km) {
        case let (d?, k?): return "\(name)まで、あと\(d)日、または\(k)キロです。"
        case let (d?, nil): return "\(name)まで、あと\(d)日です。"
        case let (nil, k?): return "\(name)まで、あと\(k)キロです。"
        case (nil, nil): return "\(name)の時期が近づいています。"
        }
    }

    /// 距離で判定する項目があるのに走行距離が古い・未登録のときの一文。
    func staleOdometerSentence(for data: MaintenanceData, now: Date) -> String? {
        let usesKm = data.items.contains { $0.isEnabled && $0.intervalKm != nil }
        guard usesKm else { return nil }
        guard let days = evaluator.daysSinceOdometerUpdate(data.vehicle, now: now) else {
            return "走行距離がまだ登録されていません。"
        }
        guard days >= data.settings.staleOdometerDays else { return nil }
        return "走行距離が\(days)日間更新されていません。"
    }
}

/// iPhone のローカル通知の予定。UserNotifications に依存しない形で計算だけ行う。
public struct PlannedNotification: Hashable, Sendable {
    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String
}

public struct NotificationPlanner: Sendable {
    public var evaluator: MaintenanceEvaluator
    /// 通知する時刻（時）。
    public var hour: Int

    public init(evaluator: MaintenanceEvaluator = MaintenanceEvaluator(), hour: Int = 9) {
        self.evaluator = evaluator
        self.hour = hour
    }

    /// 日付で期限がある項目について「期限の soonDays 日前」と「期限当日」の通知を作る。過去の日時は除く。
    public func plan(for data: MaintenanceData, now: Date) -> [PlannedNotification] {
        let calendar = evaluator.calendar
        let lead = data.settings.soonDays
        var result: [PlannedNotification] = []

        for item in data.items where item.isEnabled {
            guard let due = evaluator.dueDate(of: item) else { continue }
            let candidates: [(suffix: String, day: Date?, body: String)] = [
                ("lead", calendar.date(byAdding: .day, value: -lead, to: due), "\(item.name)まで、あと\(lead)日です。"),
                ("due", due, "\(item.name)は、今日が期限です。"),
            ]
            for c in candidates {
                guard let day = c.day,
                      let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                      fire > now else { continue }
                result.append(PlannedNotification(
                    id: "\(item.id.uuidString)-\(c.suffix)",
                    fireDate: fire,
                    title: "\(data.vehicle.name)のメンテナンス",
                    body: c.body
                ))
            }
        }
        return result.sorted { $0.fireDate < $1.fireDate }
    }
}
