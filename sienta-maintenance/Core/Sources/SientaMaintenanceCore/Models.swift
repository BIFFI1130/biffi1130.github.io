import Foundation

/// メンテナンス項目（オイル交換、車検など）。
///
/// 期限は「前回実施日 + 間隔(月)」と「前回実施時の走行距離 + 間隔(km)」の
/// 早いほうで判定する。車検のように期限日が決まっているものは `fixedDueDate` を使う。
public struct MaintenanceItem: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// 実施間隔（月）。nil なら日付では判定しない。
    public var intervalMonths: Int?
    /// 実施間隔（km）。nil なら距離では判定しない。
    public var intervalKm: Int?
    /// 期限日が決まっている項目（車検など）。設定されていれば日付判定はこちらを優先する。
    public var fixedDueDate: Date?
    public var lastDoneDate: Date?
    public var lastDoneOdometerKm: Int?
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        intervalMonths: Int? = nil,
        intervalKm: Int? = nil,
        fixedDueDate: Date? = nil,
        lastDoneDate: Date? = nil,
        lastDoneOdometerKm: Int? = nil,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.intervalMonths = intervalMonths
        self.intervalKm = intervalKm
        self.fixedDueDate = fixedDueDate
        self.lastDoneDate = lastDoneDate
        self.lastDoneOdometerKm = lastDoneOdometerKm
        self.isEnabled = isEnabled
    }
}

public struct VehicleState: Codable, Hashable, Sendable {
    public var name: String
    public var odometerKm: Int?
    public var odometerUpdatedAt: Date?

    public init(name: String = "シエンタ", odometerKm: Int? = nil, odometerUpdatedAt: Date? = nil) {
        self.name = name
        self.odometerKm = odometerKm
        self.odometerUpdatedAt = odometerUpdatedAt
    }
}

public struct AnnouncementSettings: Codable, Hashable, Sendable {
    /// 期限まで何日以内なら「そろそろ」とみなすか。
    public var soonDays: Int
    /// 期限まで何km以内なら「そろそろ」とみなすか。
    public var soonKm: Int
    /// 走行距離がこの日数以上更新されていなければ案内する。
    public var staleOdometerDays: Int
    /// 期限が近い項目をiPhoneの通知でも知らせる。
    public var notificationsEnabled: Bool

    public init(soonDays: Int = 30, soonKm: Int = 1000, staleOdometerDays: Int = 30, notificationsEnabled: Bool = false) {
        self.soonDays = soonDays
        self.soonKm = soonKm
        self.staleOdometerDays = staleOdometerDays
        self.notificationsEnabled = notificationsEnabled
    }
}

/// アプリが保存するデータ全体。
public struct MaintenanceData: Codable, Hashable, Sendable {
    public var vehicle: VehicleState
    public var items: [MaintenanceItem]
    public var settings: AnnouncementSettings

    public init(vehicle: VehicleState = VehicleState(), items: [MaintenanceItem], settings: AnnouncementSettings = AnnouncementSettings()) {
        self.vehicle = vehicle
        self.items = items
        self.settings = settings
    }

    /// 初期データ。間隔は一般的な目安なので、車のメンテナンスノートに合わせて調整する前提。
    public static func initial() -> MaintenanceData {
        MaintenanceData(items: [
            MaintenanceItem(name: "エンジンオイル交換", intervalMonths: 12, intervalKm: 15_000),
            MaintenanceItem(name: "オイルフィルター交換", intervalMonths: 24, intervalKm: 30_000),
            MaintenanceItem(name: "タイヤローテーション", intervalKm: 10_000),
            MaintenanceItem(name: "エアコンフィルター交換", intervalMonths: 12, intervalKm: 15_000),
            MaintenanceItem(name: "ワイパーゴム交換", intervalMonths: 12),
            MaintenanceItem(name: "12か月点検", intervalMonths: 12),
            MaintenanceItem(name: "車検", intervalMonths: 24),
        ])
    }
}
