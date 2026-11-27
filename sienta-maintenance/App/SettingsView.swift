import SientaMaintenanceCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var vehicleName = ""
    @State private var settings = AnnouncementSettings()

    var body: some View {
        NavigationStack {
            Form {
                Section("車") {
                    TextField("車の名前", text: $vehicleName)
                }

                Section {
                    NavigationLink {
                        ClaudeSettingsView()
                    } label: {
                        Label("Claudeに聞く", systemImage: "bubble.left.and.text.bubble.right")
                    }
                } footer: {
                    Text("CarPlay中にSiriからClaudeに質問できます。")
                }

                Section {
                    Stepper("期限の\(settings.soonDays)日前から", value: $settings.soonDays, in: 1...120)
                    Stepper("期限の\(settings.soonKm.formatted())km手前から", value: $settings.soonKm, in: 100...5_000, step: 100)
                    Stepper("走行距離が\(settings.staleOdometerDays)日更新されていなければ", value: $settings.staleOdometerDays, in: 7...180)
                } header: {
                    Text("案内のタイミング")
                }

                Section {
                    Toggle("iPhoneに通知する", isOn: $settings.notificationsEnabled)
                } footer: {
                    Text("日付で期限がある項目（車検・点検など）を、期限の\(settings.soonDays)日前と当日の朝9時に通知します。")
                }

                Section {
                    Button {
                        Speaker.shared.speak(model.announcementPreview())
                    } label: {
                        Label("今の案内を読み上げてみる", systemImage: "speaker.wave.2")
                    }
                    Text(model.announcementPreview())
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("読み上げテスト")
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. ショートカットアプリの「オートメーション」で「＋」→「CarPlay」→「接続したとき」を選び、「すぐに実行」にする")
                        Text("2. アクションに「メンテナンス案内を取得」（このアプリ）を追加")
                        Text("3. 続けて「テキストを読み上げる」を追加し、入力を「メンテナンス案内」にする")
                    }
                    .font(.callout)
                } header: {
                    Text("CarPlay接続時に読み上げる設定")
                } footer: {
                    Text("知らせることがないときは何も読み上げません。")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完了") { dismiss() } }
            }
            .onAppear {
                vehicleName = model.data.vehicle.name
                settings = model.data.settings
            }
            .onChange(of: vehicleName) { _, name in
                let trimmed = name.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty { model.updateVehicleName(trimmed) }
            }
            .onChange(of: settings) { old, new in
                model.updateSettings(new)
                if new.notificationsEnabled && !old.notificationsEnabled {
                    Task {
                        if await NotificationScheduler.requestAuthorization() {
                            NotificationScheduler.reschedule(for: model.data)
                        } else {
                            settings.notificationsEnabled = false
                        }
                    }
                }
            }
        }
    }
}
