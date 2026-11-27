import XCTest
@testable import SientaMaintenanceCore

final class SientaMaintenanceCoreTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    var evaluator: MaintenanceEvaluator { MaintenanceEvaluator(calendar: calendar) }
    var builder: AnnouncementBuilder { AnnouncementBuilder(evaluator: evaluator) }

    func data(_ items: [MaintenanceItem], odometer: Int? = 20_000, updated: Date? = nil) -> MaintenanceData {
        MaintenanceData(
            vehicle: VehicleState(name: "シエンタ", odometerKm: odometer, odometerUpdatedAt: updated ?? date(2026, 11, 20)),
            items: items
        )
    }

    // MARK: - 判定

    func testOkWhenFarFromDue() {
        let item = MaintenanceItem(name: "エンジンオイル交換", intervalMonths: 12, intervalKm: 15_000,
                                   lastDoneDate: date(2026, 6, 1), lastDoneOdometerKm: 15_000)
        let s = evaluator.status(of: item, vehicle: data([]).vehicle, settings: .init(), now: date(2026, 11, 27))
        XCTAssertEqual(s.dueDate, date(2027, 6, 1))
        XCTAssertEqual(s.dueOdometerKm, 30_000)
        XCTAssertEqual(s.kmRemaining, 10_000)
        XCTAssertEqual(s.level, .ok)
    }

    func testSoonByKmAndOverdueByDate() {
        let item = MaintenanceItem(name: "オイル", intervalMonths: 6, intervalKm: 5_000,
                                   lastDoneDate: date(2026, 5, 20), lastDoneOdometerKm: 15_500)
        let s = evaluator.status(of: item, vehicle: data([]).vehicle, settings: .init(), now: date(2026, 11, 27))
        XCTAssertEqual(s.kmRemaining, 500)
        XCTAssertEqual(s.kmLevel, .soon)
        XCTAssertEqual(s.daysRemaining, -7)
        XCTAssertEqual(s.dateLevel, .overdue)
        XCTAssertEqual(s.level, .overdue)
    }

    func testDueTodayIsSoonNotOverdue() {
        let item = MaintenanceItem(name: "ワイパー", intervalMonths: 12, lastDoneDate: date(2025, 11, 27, 8))
        let s = evaluator.status(of: item, vehicle: data([]).vehicle, settings: .init(), now: date(2026, 11, 27, 23))
        XCTAssertEqual(s.daysRemaining, 0)
        XCTAssertEqual(s.level, .soon)
    }

    func testNotConfiguredWithoutHistory() {
        let item = MaintenanceItem(name: "オイル", intervalMonths: 12, intervalKm: 15_000)
        let s = evaluator.status(of: item, vehicle: data([]).vehicle, settings: .init(), now: date(2026, 11, 27))
        XCTAssertEqual(s.level, .notConfigured)
    }

    func testKmUnknownWithoutCurrentOdometer() {
        let item = MaintenanceItem(name: "タイヤ", intervalKm: 10_000, lastDoneOdometerKm: 5_000)
        let s = evaluator.status(of: item, vehicle: VehicleState(), settings: .init(), now: date(2026, 11, 27))
        XCTAssertNil(s.kmRemaining)
        XCTAssertEqual(s.level, .notConfigured)
    }

    func testFixedDueDateTakesPriority() {
        let item = MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2026, 12, 20),
                                   lastDoneDate: date(2020, 1, 1))
        let s = evaluator.status(of: item, vehicle: data([]).vehicle, settings: .init(), now: date(2026, 11, 27))
        XCTAssertEqual(s.daysRemaining, 23)
        XCTAssertEqual(s.level, .soon)
    }

    func testStatusesSortedByUrgencyAndSkipDisabled() {
        let d = data([
            MaintenanceItem(name: "A_ok", intervalMonths: 12, lastDoneDate: date(2026, 10, 1)),
            MaintenanceItem(name: "B_soon20", intervalMonths: 12, lastDoneDate: date(2025, 12, 17)),
            MaintenanceItem(name: "C_over", intervalMonths: 12, lastDoneDate: date(2025, 10, 1)),
            MaintenanceItem(name: "D_soon5", intervalMonths: 12, lastDoneDate: date(2025, 12, 2)),
            MaintenanceItem(name: "E_off", intervalMonths: 12, lastDoneDate: date(2020, 1, 1), isEnabled: false),
        ])
        let names = evaluator.statuses(for: d, now: date(2026, 11, 27)).map(\.item.name)
        XCTAssertEqual(names, ["C_over", "D_soon5", "B_soon20", "A_ok"])
    }

    // MARK: - 実施記録

    func testMarkDoneUpdatesHistoryAndOdometer() {
        var d = data([MaintenanceItem(name: "オイル", intervalMonths: 12, intervalKm: 15_000)])
        let id = d.items[0].id
        d.markDone(itemID: id, on: date(2026, 11, 27), odometerKm: 21_000, calendar: calendar)
        XCTAssertEqual(d.items[0].lastDoneDate, date(2026, 11, 27))
        XCTAssertEqual(d.items[0].lastDoneOdometerKm, 21_000)
        XCTAssertEqual(d.vehicle.odometerKm, 21_000)
    }

    func testMarkDoneDoesNotLowerOdometer() {
        var d = data([MaintenanceItem(name: "オイル", intervalKm: 15_000)], odometer: 30_000)
        d.markDone(itemID: d.items[0].id, on: date(2026, 11, 27), odometerKm: 25_000, calendar: calendar)
        XCTAssertEqual(d.vehicle.odometerKm, 30_000)
    }

    func testMarkDoneAdvancesShakenEvenWhenDoneEarly() {
        var d = data([MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2026, 12, 20))])
        d.markDone(itemID: d.items[0].id, on: date(2026, 11, 27), odometerKm: nil, calendar: calendar)
        XCTAssertEqual(d.items[0].fixedDueDate, date(2028, 12, 20))
    }

    func testMarkDoneAdvancesShakenPastDoneDate() {
        var d = data([MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2022, 12, 20))])
        d.markDone(itemID: d.items[0].id, on: date(2026, 11, 27), odometerKm: nil, calendar: calendar)
        XCTAssertEqual(d.items[0].fixedDueDate, date(2026, 12, 20))
    }

    // MARK: - 読み上げ文

    func testAnnouncementEmptyWhenNothingDue() {
        let d = data([MaintenanceItem(name: "オイル", intervalMonths: 12, intervalKm: 15_000,
                                      lastDoneDate: date(2026, 10, 1), lastDoneOdometerKm: 19_000)])
        XCTAssertEqual(builder.build(for: d, now: date(2026, 11, 27)), "")
        XCTAssertEqual(builder.build(for: d, now: date(2026, 11, 27), includeWhenNothingDue: true),
                       "シエンタのメンテナンスは、近いうちに必要なものはありません。")
    }

    func testAnnouncementSentences() {
        let d = data([
            MaintenanceItem(name: "エンジンオイル交換", intervalMonths: 12, intervalKm: 15_000,
                            lastDoneDate: date(2026, 6, 1), lastDoneOdometerKm: 5_800),
            MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2026, 12, 22)),
            MaintenanceItem(name: "12か月点検", intervalMonths: 12, lastDoneDate: date(2025, 11, 15)),
        ])
        XCTAssertEqual(
            builder.build(for: d, now: date(2026, 11, 27)),
            "シエンタのメンテナンスのお知らせです。"
            + "12か月点検は、時期を12日過ぎています。"
            + "エンジンオイル交換まで、あと800キロです。"
            + "車検まで、あと25日です。"
        )
    }

    func testAnnouncementBothOverdueAndToday() {
        let over = ItemStatus(item: MaintenanceItem(name: "オイル"), daysRemaining: -3, kmRemaining: -200,
                              dateLevel: .overdue, kmLevel: .overdue)
        XCTAssertEqual(AnnouncementBuilder.sentence(for: over), "オイルは、時期を3日、目安の距離を200キロ過ぎています。")
        let today = ItemStatus(item: MaintenanceItem(name: "車検"), daysRemaining: 0, dateLevel: .soon, kmLevel: .notConfigured)
        XCTAssertEqual(AnnouncementBuilder.sentence(for: today), "車検は、今日が期限です。")
        let both = ItemStatus(item: MaintenanceItem(name: "オイル"), daysRemaining: 10, kmRemaining: 300,
                              dateLevel: .soon, kmLevel: .soon)
        XCTAssertEqual(AnnouncementBuilder.sentence(for: both), "オイルまで、あと10日、または300キロです。")
    }

    func testAnnouncementLimitsItemsAndMentionsRest() {
        let items = (1...5).map { MaintenanceItem(name: "項目\($0)", intervalMonths: 12, lastDoneDate: date(2025, 11, $0)) }
        let text = builder.build(for: data(items, odometer: nil), now: date(2026, 11, 27))
        XCTAssertTrue(text.contains("ほかに2件あります。"))
        XCTAssertEqual(text.components(separatedBy: "過ぎています。").count - 1, 3)
    }

    func testStaleOdometer() {
        let item = MaintenanceItem(name: "タイヤ", intervalKm: 10_000, lastDoneOdometerKm: 15_000)
        let stale = data([item], updated: date(2026, 10, 1))
        XCTAssertEqual(builder.build(for: stale, now: date(2026, 11, 27)),
                       "シエンタのメンテナンスのお知らせです。走行距離が57日間更新されていません。")
        let missing = data([item], odometer: nil, updated: nil)
        var m = missing; m.vehicle.odometerUpdatedAt = nil
        XCTAssertTrue(builder.build(for: m, now: date(2026, 11, 27)).hasSuffix("走行距離がまだ登録されていません。"))
    }

    // MARK: - 通知

    func testNotificationPlan() {
        let d = data([
            MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2027, 1, 20)),
            MaintenanceItem(name: "点検", intervalMonths: 12, lastDoneDate: date(2025, 12, 10)), // 期限 2026/12/10、30日前は過去
            MaintenanceItem(name: "タイヤ", intervalKm: 10_000, lastDoneOdometerKm: 0),          // 日付期限なし
        ])
        let plan = NotificationPlanner(evaluator: evaluator).plan(for: d, now: date(2026, 11, 27))
        XCTAssertEqual(plan.map(\.body), [
            "点検は、今日が期限です。",
            "車検まで、あと30日です。",
            "車検は、今日が期限です。",
        ])
        XCTAssertEqual(plan[0].fireDate, date(2026, 12, 10, 9))
        XCTAssertEqual(plan[1].fireDate, date(2026, 12, 21, 9))
    }

    // MARK: - 保存

    func testRepositoryRoundTripAndInitial() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("m.json")
        let repo = MaintenanceRepository(fileURL: url)
        XCTAssertEqual(try repo.load().items.count, MaintenanceData.initial().items.count)
        var d = data([MaintenanceItem(name: "車検", intervalMonths: 24, fixedDueDate: date(2027, 1, 20))])
        d.settings.soonKm = 500
        try repo.save(d)
        XCTAssertEqual(try repo.load(), d)
    }
}
