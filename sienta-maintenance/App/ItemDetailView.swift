import SientaMaintenanceCore
import SwiftUI

struct ItemDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MaintenanceItem
    @State private var showingDone = false
    @State private var confirmingDelete = false

    init(item: MaintenanceItem) {
        _draft = State(initialValue: item)
    }

    var body: some View {
        Form {
            Section {
                StatusRow(status: model.evaluator.status(of: draft, vehicle: model.data.vehicle, settings: model.data.settings, now: .now))
                Button {
                    showingDone = true
                } label: {
                    Label("実施済みにする", systemImage: "checkmark.seal")
                }
            }

            Section("項目") {
                TextField("名前", text: $draft.name)
                Toggle("案内・通知の対象にする", isOn: $draft.isEnabled)
            }

            Section {
                LabeledContent("月ごと") {
                    TextField("なし", text: IntText.binding($draft.intervalMonths))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                LabeledContent("kmごと") {
                    TextField("なし", text: IntText.binding($draft.intervalKm))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                OptionalDatePicker(title: "期限日を指定する", date: $draft.fixedDueDate)
            } header: {
                Text("間隔")
            } footer: {
                Text("月とkmの両方を入れると、早いほうで判定します。車検のように期限日が決まっているものは「期限日を指定する」をオンにしてください（実施済みにすると「月ごと」の分だけ先へ進みます）。初期値は一般的な目安なので、車検証やメンテナンスノートに合わせて調整してください。")
            }

            Section("前回の実施") {
                OptionalDatePicker(title: "実施日を登録", date: $draft.lastDoneDate)
                LabeledContent("走行距離(km)") {
                    TextField("未登録", text: IntText.binding($draft.lastDoneOdometerKm))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
            }

            Section {
                Button("この項目を削除", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(draft.name)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: draft) { _, newValue in model.updateItem(newValue) }
        .sheet(isPresented: $showingDone) {
            MarkDoneSheet(item: draft) { date, km in
                model.markDone(id: draft.id, on: date, odometerKm: km)
                if let updated = model.item(id: draft.id) { draft = updated }
            }
        }
        .confirmationDialog("「\(draft.name)」を削除しますか？", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                model.deleteItem(id: draft.id)
                dismiss()
            }
        }
    }
}

struct MarkDoneSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let item: MaintenanceItem
    let onSave: (Date, Int?) -> Void

    @State private var date = Date()
    @State private var km: Int?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("実施日", selection: $date, in: ...Date(), displayedComponents: .date)
                    LabeledContent("走行距離(km)") {
                        TextField("未入力", text: IntText.binding($km))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("走行距離が現在の登録値より大きければ、現在の走行距離も更新します。")
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("記録") {
                        onSave(date, km)
                        dismiss()
                    }
                }
            }
            .onAppear { km = model.data.vehicle.odometerKm }
        }
        .presentationDetents([.medium])
    }
}

/// オン/オフできる日付入力。オフなら nil。
struct OptionalDatePicker: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        Toggle(title, isOn: Binding(
            get: { date != nil },
            set: { date = $0 ? (date ?? Date()) : nil }
        ))
        if let current = date {
            DatePicker("日付", selection: Binding(get: { current }, set: { date = $0 }), displayedComponents: .date)
        }
    }
}
