import Foundation
import Observation
import SientaMaintenanceCore

extension MaintenanceRepository {
    /// アプリ画面とショートカット（App Intents）で共有する保存先。
    static var app: MaintenanceRepository {
        let url = (try? MaintenanceRepository.defaultFileURL())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("maintenance.json")
        return MaintenanceRepository(fileURL: url)
    }
}

@MainActor
@Observable
final class AppModel {
    private(set) var data: MaintenanceData
    var errorMessage: String?

    private let repository = MaintenanceRepository.app
    let evaluator = MaintenanceEvaluator()

    init() {
        do {
            data = try repository.load()
        } catch {
            data = .initial()
            errorMessage = "データを読み込めませんでした: \(error.localizedDescription)"
        }
    }

    /// ショートカットから走行距離が更新されている場合があるので、画面表示時に読み直す。
    func reload() {
        if let loaded = try? repository.load() { data = loaded }
    }

    var statuses: [ItemStatus] { evaluator.statuses(for: data, now: .now) }
    var disabledItems: [MaintenanceItem] { data.items.filter { !$0.isEnabled } }

    func item(id: UUID) -> MaintenanceItem? { data.items.first { $0.id == id } }

    func updateItem(_ item: MaintenanceItem) {
        guard let index = data.items.firstIndex(where: { $0.id == item.id }), data.items[index] != item else { return }
        data.items[index] = item
        save()
    }

    func addItem() -> UUID {
        let item = MaintenanceItem(name: "新しい項目", intervalMonths: 12)
        data.items.append(item)
        save()
        return item.id
    }

    func deleteItem(id: UUID) {
        data.items.removeAll { $0.id == id }
        save()
    }

    func markDone(id: UUID, on date: Date, odometerKm: Int?) {
        data.markDone(itemID: id, on: date, odometerKm: odometerKm)
        save()
    }

    func updateOdometer(_ km: Int) {
        data.updateOdometer(km, at: .now)
        save()
    }

    func updateVehicleName(_ name: String) {
        guard data.vehicle.name != name else { return }
        data.vehicle.name = name
        save()
    }

    func updateSettings(_ settings: AnnouncementSettings) {
        guard data.settings != settings else { return }
        data.settings = settings
        save()
    }

    func announcementPreview() -> String {
        AnnouncementBuilder(evaluator: evaluator).build(for: data, now: .now, includeWhenNothingDue: true)
    }

    private func save() {
        do {
            try repository.save(data)
            NotificationScheduler.reschedule(for: data)
        } catch {
            errorMessage = "保存できませんでした: \(error.localizedDescription)"
        }
    }
}
