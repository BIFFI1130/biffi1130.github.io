# シエンタメンテ（メンテナンス通知アプリ）

オイル交換・車検・点検などの時期を管理し、**CarPlay に接続したときに車のスピーカーで読み上げる** iPhone アプリです。
CarPlay アプリとしての使用許可（entitlement）は不要で、iOS 標準の「ショートカット」のオートメーションを使って読み上げます。

## できること

- メンテナンス項目ごとに「○か月ごと」「○kmごと」（両方なら早いほう）で期限を判定
- 車検のように期限日が決まっている項目にも対応（実施済みにすると次の期限へ自動で進む）
- 期限が近い・過ぎた項目を一覧で色分け表示
- **CarPlay 接続時に読み上げ**（例：「シエンタのメンテナンスのお知らせです。エンジンオイル交換まで、あと800キロです。車検まで、あと25日です。」）
  - 知らせることがなければ何も話しません
  - 走行距離がしばらく更新されていなければ、それも知らせます
- Siri で操作
  - 「シエンタメンテでメンテナンス確認」
  - 「シエンタメンテの走行距離を更新」→「今の走行距離は何キロですか？」に答えて記録
- 期限の30日前と当日の朝に iPhone へ通知（設定でオン）

初期の項目と間隔は一般的な目安です。メンテナンスノートや車検証に合わせて調整してください。

| 項目 | 初期の間隔 |
|---|---|
| エンジンオイル交換 | 12か月 / 15,000km |
| オイルフィルター交換 | 24か月 / 30,000km |
| タイヤローテーション | 10,000km |
| エアコンフィルター交換 | 12か月 / 15,000km |
| ワイパーゴム交換 | 12か月 |
| 12か月点検 | 12か月 |
| 車検 | 24か月（期限日を指定して使う） |

## ビルド方法（Mac）

必要なもの：Xcode 15 以降、iOS 17 以降の iPhone

1. XcodeGen をインストールして Xcode プロジェクトを作る
   ```sh
   brew install xcodegen
   cd sienta-maintenance
   xcodegen generate
   open SientaMaintenance.xcodeproj
   ```
2. Xcode でターゲット「SientaMaintenance」→「Signing & Capabilities」を開き、Team を自分のアカウントにする。
   Bundle Identifier（初期値 `com.example.sientamaintenance`）は自分用のものに変更する。
3. iPhone をつないで実行する。

CarPlay の特別な許可は使っていないので、無料の Apple ID でも実機に入れられます（無料の場合は7日ごとに入れ直しが必要です）。

## CarPlay 接続時に読み上げる設定

1. iPhone の「ショートカット」アプリ →「オートメーション」→「＋」
2. 「CarPlay」→「接続」を選び、「すぐに実行」にする
3. アクションに「メンテナンス案内を取得」（シエンタメンテ）を追加
4. 続けて「テキストを読み上げる」を追加し、読み上げる内容を「メンテナンス案内」にする

アプリの「設定」→「今の案内を読み上げてみる」で、読み上げ内容を事前に確認できます。

## 構成

```
sienta-maintenance/
├── project.yml        XcodeGen の設定
├── App/               iPhone アプリ（SwiftUI・App Intents）
│   ├── SientaMaintenanceApp.swift
│   ├── AppModel.swift             画面用のデータ管理
│   ├── ContentView.swift          一覧・走行距離入力
│   ├── ItemDetailView.swift       項目の編集・実施記録
│   ├── SettingsView.swift         設定・読み上げテスト
│   ├── MaintenanceIntents.swift   ショートカット / Siri 用のアクション
│   └── NotificationScheduler.swift
└── Core/              期限判定・読み上げ文・保存のロジック（Swift Package）
    ├── Sources/SientaMaintenanceCore/
    └── Tests/SientaMaintenanceCoreTests/
```

ロジックのテストは `cd Core && swift test` で実行できます（Mac・Linux どちらでも可）。
