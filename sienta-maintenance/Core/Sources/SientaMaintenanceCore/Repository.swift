import Foundation

/// JSONファイルでデータを保存・読み込みする。アプリ画面とショートカット（App Intents）の両方から使う。
public struct MaintenanceRepository: Sendable {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// アプリの Application Support 内の既定の保存先。
    public static func defaultFileURL() throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return dir.appendingPathComponent("maintenance.json")
    }

    /// 保存済みデータを読む。まだファイルがなければ初期データを返す。
    public func load() throws -> MaintenanceData {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return .initial() }
        let data = try Data(contentsOf: fileURL)
        return try Self.decoder.decode(MaintenanceData.self, from: data)
    }

    public func save(_ value: MaintenanceData) throws {
        let data = try Self.encoder.encode(value)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
