import Foundation

public enum DueLevel: Int, Comparable, Sendable {
    /// 前回実施日・走行距離が未登録で判定できない。
    case notConfigured = 0
    case ok = 1
    /// 期限が近い。
    case soon = 2
    /// 期限を過ぎている。
    case overdue = 3

    public static func < (lhs: DueLevel, rhs: DueLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// ある時点でのメンテナンス項目の状態。
public struct ItemStatus: Identifiable, Hashable, Sendable {
    public var item: MaintenanceItem
    public var dueDate: Date?
    public var dueOdometerKm: Int?
    /// 期限日までの日数（今日が期限なら 0、過ぎていれば負）。
    public var daysRemaining: Int?
    /// 期限の走行距離までの残り（超えていれば負）。現在の走行距離が未登録なら nil。
    public var kmRemaining: Int?
    public var dateLevel: DueLevel
    public var kmLevel: DueLevel

    public var id: UUID { item.id }
    public var level: DueLevel { max(dateLevel, kmLevel) }
}

public struct MaintenanceEvaluator: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func dueDate(of item: MaintenanceItem) -> Date? {
        if let fixed = item.fixedDueDate { return fixed }
        guard let last = item.lastDoneDate, let months = item.intervalMonths else { return nil }
        return calendar.date(byAdding: .month, value: months, to: last)
    }

    public func dueOdometerKm(of item: MaintenanceItem) -> Int? {
        guard let last = item.lastDoneOdometerKm, let interval = item.intervalKm else { return nil }
        return last + interval
    }

    public func status(of item: MaintenanceItem, vehicle: VehicleState, settings: AnnouncementSettings, now: Date) -> ItemStatus {
        let dueDate = dueDate(of: item)
        let dueKm = dueOdometerKm(of: item)

        let days = dueDate.map { daysBetween(now, $0) }
        let km: Int? = {
            guard let dueKm, let current = vehicle.odometerKm else { return nil }
            return dueKm - current
        }()

        func level(_ remaining: Int?, soonThreshold: Int) -> DueLevel {
            guard let remaining else { return .notConfigured }
            if remaining < 0 { return .overdue }
            if remaining <= soonThreshold { return .soon }
            return .ok
        }

        return ItemStatus(
            item: item,
            dueDate: dueDate,
            dueOdometerKm: dueKm,
            daysRemaining: days,
            kmRemaining: km,
            dateLevel: level(days, soonThreshold: settings.soonDays),
            kmLevel: level(km, soonThreshold: settings.soonKm)
        )
    }

    /// 有効な項目の状態を、急ぐものから順に返す。
    public func statuses(for data: MaintenanceData, now: Date) -> [ItemStatus] {
        data.items
            .filter(\.isEnabled)
            .map { status(of: $0, vehicle: data.vehicle, settings: data.settings, now: now) }
            .sorted(by: Self.urgencyOrder)
    }

    /// 走行距離の最終更新からの日数。未登録なら nil。
    public func daysSinceOdometerUpdate(_ vehicle: VehicleState, now: Date) -> Int? {
        vehicle.odometerUpdatedAt.map { daysBetween($0, now) }
    }

    /// 暦日ベースの日数差（時刻は無視）。
    public func daysBetween(_ from: Date, _ to: Date) -> Int {
        let start = calendar.startOfDay(for: from)
        let end = calendar.startOfDay(for: to)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    static func urgencyOrder(_ a: ItemStatus, _ b: ItemStatus) -> Bool {
        if a.level != b.level { return a.level > b.level }
        let aKey = urgencyKey(a)
        let bKey = urgencyKey(b)
        if aKey != bKey { return aKey < bKey }
        return a.item.name < b.item.name
    }

    /// 同じレベル同士の並び順用。日数と、距離を日数換算（1日50km想定）した値の小さいほう。
    private static func urgencyKey(_ s: ItemStatus) -> Double {
        let byDays = s.daysRemaining.map(Double.init) ?? .infinity
        let byKm = s.kmRemaining.map { Double($0) / 50 } ?? .infinity
        return min(byDays, byKm)
    }
}

extension MaintenanceData {
    /// 項目を実施済みにする。
    ///
    /// 期限日が決まっている項目（車検など）は、期限前に実施しても期限日を間隔ぶん先へ進める
    /// （車検は満了日の1か月前から受けても、次の満了日は元の満了日の2年後になるため）。
    public mutating func markDone(itemID: UUID, on date: Date, odometerKm: Int?, calendar: Calendar = .current) {
        guard let index = items.firstIndex(where: { $0.id == itemID }) else { return }
        var item = items[index]
        item.lastDoneDate = date
        if let odometerKm { item.lastDoneOdometerKm = odometerKm }

        if let current = item.fixedDueDate, let months = item.intervalMonths, months > 0,
           var fixed = calendar.date(byAdding: .month, value: months, to: current) {
            while fixed <= date {
                guard let next = calendar.date(byAdding: .month, value: months, to: fixed) else { break }
                fixed = next
            }
            item.fixedDueDate = fixed
        }
        items[index] = item

        if let odometerKm, odometerKm >= (vehicle.odometerKm ?? 0) {
            updateOdometer(odometerKm, at: date)
        }
    }

    public mutating func updateOdometer(_ km: Int, at date: Date) {
        vehicle.odometerKm = km
        vehicle.odometerUpdatedAt = date
    }
}
