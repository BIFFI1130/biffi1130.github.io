import SientaMaintenanceCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [UUID] = []
    @State private var showingOdometer = false
    @State private var showingSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("走行距離") {
                    Button {
                        showingOdometer = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(Format.odometer(model.data.vehicle.odometerKm))
                                    .font(.title2.bold())
                                Text(Format.updatedAt(model.data.vehicle.odometerUpdatedAt))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "square.and.pencil")
                        }
                    }
                    .foregroundStyle(.primary)
                }

                Section("メンテナンス") {
                    ForEach(model.statuses) { status in
                        NavigationLink(value: status.item.id) {
                            StatusRow(status: status)
                        }
                    }
                }

                if !model.disabledItems.isEmpty {
                    Section("無効にした項目") {
                        ForEach(model.disabledItems) { item in
                            NavigationLink(item.name, value: item.id)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("\(model.data.vehicle.name)メンテ")
            .navigationDestination(for: UUID.self) { id in
                if let item = model.item(id: id) {
                    ItemDetailView(item: item)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showingSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("設定")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { path.append(model.addItem()) } label: { Image(systemName: "plus") }
                        .accessibilityLabel("項目を追加")
                }
            }
            .sheet(isPresented: $showingOdometer) { OdometerSheet() }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .alert("エラー", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload() }
        }
    }
}

struct StatusRow: View {
    let status: ItemStatus

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: Format.symbol(status.level))
                .foregroundStyle(Format.color(status.level))
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(status.item.name)
                Text(Format.detail(status))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct OdometerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var km: Int?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例: 12345", text: IntText.binding($km))
                        .keyboardType(.numberPad)
                        .font(.title2)
                } header: {
                    Text("現在の走行距離（km）")
                } footer: {
                    Text("メーターのオドメーターの数字を入力します。Siriに「シエンタメンテの走行距離を更新」と話しかけても記録できます。")
                }
            }
            .navigationTitle("走行距離を更新")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if let km { model.updateOdometer(km) }
                        dismiss()
                    }
                    .disabled((km ?? 0) <= 0)
                }
            }
            .onAppear { km = model.data.vehicle.odometerKm }
        }
        .presentationDetents([.medium])
    }
}

/// 表示用の文字列や色。
enum Format {
    static func odometer(_ km: Int?) -> String {
        km.map { "\($0.formatted()) km" } ?? "未登録"
    }

    static func updatedAt(_ date: Date?) -> String {
        guard let date else { return "タップして登録" }
        return "\(date.formatted(date: .abbreviated, time: .omitted)) 更新"
    }

    static func detail(_ s: ItemStatus) -> String {
        var parts: [String] = []
        if let days = s.daysRemaining, let due = s.dueDate {
            let dueText = due.formatted(.dateTime.year().month().day())
            switch days {
            case ..<0: parts.append("\(-days)日超過（\(dueText)）")
            case 0: parts.append("今日まで")
            default: parts.append("あと\(days)日（\(dueText)）")
            }
        }
        if let km = s.kmRemaining {
            parts.append(km < 0 ? "\((-km).formatted())km超過" : "あと\(km.formatted())km")
        } else if s.dueOdometerKm != nil {
            parts.append("走行距離が未登録")
        }
        if parts.isEmpty { return "前回の実施を登録してください" }
        return parts.joined(separator: " / ")
    }

    static func symbol(_ level: DueLevel) -> String {
        switch level {
        case .overdue: "exclamationmark.triangle.fill"
        case .soon: "clock.fill"
        case .ok: "checkmark.circle.fill"
        case .notConfigured: "questionmark.circle"
        }
    }

    static func color(_ level: DueLevel) -> Color {
        switch level {
        case .overdue: .red
        case .soon: .orange
        case .ok: .green
        case .notConfigured: .secondary
        }
    }
}

/// Int? を数字のみの TextField で編集するためのヘルパー。
enum IntText {
    static func binding(_ value: Binding<Int?>) -> Binding<String> {
        Binding(
            get: { value.wrappedValue.map(String.init) ?? "" },
            set: { text in
                let digits = text.filter { $0.isASCII && $0.isNumber }
                value.wrappedValue = digits.isEmpty ? nil : Int(digits)
            }
        )
    }
}
