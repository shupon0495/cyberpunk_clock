# KEIKO UI 設計・画面仕様書

本書は、KEIKO アプリの UI 層（`router/`・`layouts/`・`pages/`・`widgets/`）における画面構成、遷移、および既存 Provider（BLE 状態機械・登録済み機器・外観設定）との連携方針を定める。

細かい余白やビジュアル表現は実装しながら調整する前提とし、本書では手戻りが起きやすい **画面の責務境界・遷移フロー・BLE 状態との連携ルール** を中心に定義する。

---

## 1. 画面一覧と責務の境界

画面の役割は **「何を操作する画面か（対象）」** で明確に分離する。時計や BLE 機器に関する操作は `Devices` / `Home` にまとめ、`Settings` はアプリ自身の設定のみを扱う。

| 画面名 | ルート | 対象 | 主な責務 |
| --- | --- | --- | --- |
| **機器一覧**（Devices） | `/devices`（初期画面） | 複数の BLE 機器 | 登録済み機器の一覧表示、接続状態の把握、登録名の変更・削除、切断、新規機器追加への導線 |
| **BLE 機器検索**（Scan） | `/devices/scan` | 周辺の未登録 BLE 機器 | スキャンの開始・停止、検出機器の一覧表示、選択機器への接続と登録 |
| **ホーム**（Home） | `/home` | 選択中（接続中）の時計 1 台 | 接続状況の確認、バッテリー残量・デバイス情報の表示、時計本体の設定・カスタマイズ |
| **設定**（Settings） | `/settings` | KEIKO アプリ自身 | 外観設定（テーマモード・アクセントカラー・フォント・壁紙）、アプリ情報、ライセンスへの導線 |
| **ライセンス**（Licenses） | `/settings/licenses`（または `showLicensePage`） | アプリの OSS 情報 | 使用パッケージのライセンス一覧表示 |

> [!NOTE]
> 既存の [app_router.dart](../lib/router/app_router.dart) では `/device` となっているが、画面責務およびディレクトリ名（`pages/devices/`）に揃えて `/devices` への統一を推奨する（移行時は `/` のリダイレクト先も `/devices` に合わせる）。

---

## 2. ルーティング・ナビゲーション設計

項目数が少ないため **BottomNavigationBar / NavigationRail などの常設ナビゲーションバーは置かない**。`/devices` をトップとしたシンプルな階層型ナビゲーションを採用する。

```mermaid
flowchart LR
    Root["/ (redirect)"] --> Devices["/devices<br/>機器一覧（トップ）"]
    Devices -->|"登録済み機器をタップ"| Home["/home<br/>時計ホーム・詳細設定"]
    Devices -->|"+ 機器を追加"| Scan["/devices/scan<br/>BLE 機器検索"]
    Scan -->|"登録・接続完了"| Home
    Devices -->|"AppBar 設定アイコン"| Settings["/settings<br/>アプリ設定"]
    Home -->|"AppBar 設定アイコン"| Settings
    Settings -->|"ライセンス"| Licenses["/settings/licenses<br/>ライセンス"]
```

### AppBar・共通レイアウト（`AppShell`）の方針

- **トップ画面（`/devices`）**
  - タイトル：`KEIKO`（または `Devices`）
  - 右側アクション：設定アイコン（`/settings` へ遷移）
  - 戻るボタンなし
- **下層画面（`/home`・`/devices/scan`・`/settings`・`/settings/licenses`）**
  - 左側：戻るボタン（`GoRouter` のスタックで前の画面へ戻る）
  - `/home` のみ右側アクションに設定アイコン（`/settings` へ遷移）を置いてもよい
- **共通ステータスバナー（任意・推奨）**
  - `AppShell`（または各画面の body 上部）に、Bluetooth 無効時・復旧必要時（`BlePhase.recoveryRequired`）の警告バナーを共通表示する領域を設ける。

---

## 3. 各画面の仕様と Provider 連携

### 3.1 機器一覧画面（`/devices`）

アプリ起動直後に表示されるトップ画面。登録済み機器の管理と、各時計への入口を担う。

- **参照・操作する Provider**
  - `registeredDevicesControllerProvider`（登録済み一覧の参照、`rename` / `remove`）
  - `bleControllerProvider`（現在の `phase`・`deviceId`・`error`、`connect` / `disconnect` / `recover`）
  - `bleAvailabilityProvider`（Bluetooth の有効状態監視）
- **表示要素**
  - 登録済み機器リスト（カードまたはリストタイル）
    - 登録名、Device ID（サブテキスト）
    - 現在の接続状態バッジ（接続中 / 接続処理中 / 未接続）
    - メニュー操作（`PopupMenuButton` 等）：登録名の変更、切断（接続中のみ）、登録解除（確認ダイアログあり）
  - 登録済みが 0 件のとき（Empty State）
    - 案内メッセージと「機器を検索して追加」ボタンを画面中央に配置
  - 新規追加ボタン（FAB `+` または AppBar アクション）→ `/devices/scan` へ遷移
- **タップ時の挙動**
  - **接続中の機器をタップ**: そのまま `/home` へ遷移する。
  - **未接続の機器をタップ（現在どの機器にも未接続）**:
    1. `bleControllerProvider.notifier.connect(device.deviceId)` を開始する（待機せず即遷移）。
    2. `/home` へ遷移し、`/home` 側で「接続中…」から接続完了後の情報表示へシームレスに切り替える。
  - **別の機器に接続中の状態で、他の未接続機器をタップ**:
    - `BleController` の仕様上、`BlePhase.connected` からの直接 `connect` は `alreadyConnectedToAnotherDevice` で拒否される。
    - そのため、確認ダイアログ等で「現在の接続を切断して切り替えますか？」を確認（または自動で `disconnect()` 完了を待ってから `connect()` を実行）したうえで `/home` へ遷移する。
- **「機器を追加（スキャン）」押下時の制約対応**
  - `BleController` の仕様上、`BlePhase.connected` 中の `startScan` は `cannotScanWhileConnected` で拒否される。
  - 接続中に追加ボタンが押された場合は、「新しい機器を検索するには現在の接続を切断する必要があります」と確認ダイアログを出し、承認されたら `disconnect()` 後に `/devices/scan` へ遷移する（または接続中は非活性＋ツールチップ案内とする）。

---

### 3.2 BLE 機器検索画面（`/devices/scan`）

周辺の BLE 機器を検索し、アプリへ新規登録する専用画面。

- **参照・操作する Provider**
  - `bleControllerProvider`（`phase`・`devices`・`hasScanned`・`error`、`startScan` / `stopScan` / `connect` / `clearScannedDevices`）
  - `registeredDevicesControllerProvider`（登録済み判定、`register`）
  - `bleAvailabilityProvider`
- **ライフサイクル**
  - 画面表示時：`phase == BlePhase.idle` かつ Bluetooth 有効であれば自動で `startScan()` を開始する。
  - 画面離脱時：`phase == BlePhase.scanning` であれば `stopScan()` を呼ぶ。
- **表示要素**
  - スキャン状態ヘッダー（スキャン中インジケータ + 停止 / 再スキャンボタン）
  - 検出機器リスト（`BleScannedDevice`）
    - 機器名（空の場合は `Unknown Device` 等のフォールバック）、Device ID、RSSI（電波強度アイコン等）
    - すでに `registeredDevicesControllerProvider` に登録済みの機器には「登録済み」バッジを表示
  - 検出 0 件時（`hasScanned == true` かつ `devices.isEmpty`）：「周辺の機器が見つかりませんでした」＋再スキャンボタン
- **検出機器タップ時の挙動**
  1. 登録名入力ダイアログを表示する（初期値は検出した機器名、未設定なら空またはデフォルト名）。
  2. 確定したら `registeredDevicesControllerProvider.notifier.register(deviceId: ..., name: ...)` で登録する。
  3. そのまま `bleControllerProvider.notifier.connect(deviceId)` を開始して `/home` へ遷移する（`BleController` は `scanning` 状態からの `connect` 時に自動でスキャン停止を挟む仕様になっている）。

---

### 3.3 ホーム画面（`/home`）

選択した時計 1 台のダッシュボード兼、時計本体の設定画面。`/devices` からタップ直後に遷移してくるため、**接続中・接続完了・接続失敗／切断** の各状態を丁寧に表現する。

- **参照・操作する Provider**
  - `bleControllerProvider`（`phase`・`deviceId`・`error`、`connect` / `disconnect` / `recover`）
  - `connectedRegisteredDeviceProvider`（接続中機器の登録名等）
  - `registeredDevicesControllerProvider`（未接続／接続中でも対象デバイスの登録名を表示したい場合）
  - `bleBatteryLevelProvider`（バッテリー残量 `Stream<int?>`）
  - `bleDeviceInfoProvider`（メーカー名・型番・FW バージョン等 `Future<BleDeviceInfo?>`）
  - （将来追加）時計本体設定用 Provider
- **状態ごとの表示切り替え**
  - **接続中（`BlePhase.connecting`）**:
    - ヘッダーに選択した時計の名前と「接続中…」のローディング表示
    - バッテリー・デバイス情報・時計設定セクションはスケルトン／プレースホルダー表示（操作不可）
  - **接続完了（`BlePhase.connected`）**:
    - 接続ステータスバッジ（接続済み）＋切断ボタン
    - **バッテリー残量カード**: `bleBatteryLevelProvider` の値（`int?`）を表示。非対応（`null`）時は「非対応」または非表示、エラー時は再読み込みボタン
    - **デバイス情報セクション**: `bleDeviceInfoProvider`（メーカー名・モデル番号・ファームウェアバージョン等）を折りたたみカードや一覧で表示
    - **時計本体設定セクション**: 今後のカスタム GATT 仕様に合わせて項目を追加する拡張領域（現段階ではプレースホルダー表示）
  - **未接続・切断後・接続失敗（`BlePhase.idle` / `BlePhase.disconnecting`）**:
    - 切断された旨または接続エラー内容（`BleControllerState.error`）を表示
    - 「再接続」ボタン（対象の `deviceId` に対して `connect()` を再実行）と「機器一覧へ戻る」導線

> [!IMPORTANT]
> `/devices` から即遷移して接続に失敗した場合、`/home` 上で「どの機器へ再接続するか」を保持できるよう、`/home` には対象 `deviceId`（例：クエリパラメータや `extra`、あるいは直近選択デバイス）を渡せる形にしておくと再接続ボタンが綺麗に実装できる。

---

### 3.4 設定画面（`/settings`）とライセンス画面（`/settings/licenses`）

KEIKO アプリ自身の外観設定とアプリ情報を管理する画面。BLE 接続状態に依存せずいつでも操作できる。

- **参照・操作する Provider**
  - `themeControllerProvider`（`Appearance` の参照、`setMode` / `setColor` / `setFont` / `reset`）
- **設定項目**
  - **テーマモード**: `ThemeMode.system` / `ThemeMode.light` / `ThemeMode.dark`（SegmentedButton や Radio 等）
  - **アクセントカラー**: プリセットカラー選択 ＋ HEX 入力（`Appearance.parseColor` / `Appearance.formatHexColor` を活用）
  - **フォント**: `AppearanceFont`（`System default` / `Orbitron` / `Space Mono`）の選択
  - **壁紙**: （将来実装。保存方式決定後に追加）
  - **外観設定のリセット**: 確認後に `themeControllerProvider.notifier.reset()` を実行
  - **アプリ情報**: バージョン表示、ライセンス画面への遷移（Flutter 標準の `showLicensePage` または `/settings/licenses`）

---

## 4. BLE 状態機械との連携・共通 UI ルール

[ble_architecture.md](ble_architecture.md) で定義された単一状態機械（`BleController`）の制約を UI 側で破らないよう、以下の共通ルールを設ける。

### 4.1 `BlePhase` ごとの UI 方針

| `BlePhase` | 状態の意味 | UI の振る舞い |
| --- | --- | --- |
| `idle` | 待機中 | スキャン開始・接続ボタンを有効化 |
| `startingScan` / `stoppingScan` | スキャン遷移中 | スキャン系ボタンをローディング／非活性（`isBusy`） |
| `scanning` | スキャン中 | 検出リストをリアルタイム更新、停止ボタン表示、機器タップで接続可 |
| `connecting` / `disconnecting` | 接続・切断遷移中 | 接続系ボタンをローディング／非活性（`isBusy`） |
| `connected` | 接続中 | 切断ボタン有効。スキャン開始や別機器への直接接続は事前切断フローを経由 |
| `recoveryRequired` | 復旧が必要 | **共通警告バナー**を表示し、全 BLE 操作をロック。「状態を復旧する」ボタンから `recover()` を実行 |

### 4.2 Bluetooth 無効・権限・エラーの見せ方

- **Bluetooth 無効時（`bleAvailabilityProvider` が `poweredOn` 以外）**
  - 画面上部に常設の警告バナーを表示（例：「Bluetooth がオフになっています。設定から有効にしてください」）。
  - 初回取得タイムアウト等で `bleAvailabilityProvider` が `AsyncError` になった場合も警告バナーを表示し、「再確認」ボタン（`ref.invalidate(bleAvailabilityProvider)`）から再取得・再購読できる導線を提供する。
- **操作結果エラー（`BleControllerState.error` / `BleErrorCode`）**
  - 一時的な操作失敗（タイムアウト、接続失敗、スキャン失敗、切断失敗など）は **Snackbar** または対象画面内のエラーカードでユーザー向けメッセージに変換して表示する（生の例外文字列をそのまま出さない）。
  - 切断失敗時などは `BlePhase.connected` に復帰した状態で `BleControllerState.error` が記録されるため、`connected` 中であってもエラーを隠さず表示する。
  - `BleErrorCode` → ユーザー向け日本語メッセージへの変換関数は `widgets/` または専用のプレゼンテーションヘルパーに集約する。
- **永続化エラー（`AppearanceUpdateResult.failure` / `RegisteredDeviceUpdateResult.failure`）**
  - 操作元の画面で Snackbar を表示して失敗を通知する。

---

## 5. デザイン・テーマ・レスポンシブ方針

- **テーマ基盤**: `Appearance.theme(Brightness)` が生成する Material 3 の `ThemeData`（`ColorScheme.fromSeed` + `fontFamily`）を前提とし、ハードコードされた色ではなく `Theme.of(context).colorScheme` を基本として使用する。
- **タップフィードバック**: ボタン・リスト等のタップ時に広がるリップルアニメーションは使用しない（`ThemeData` で `splashFactory: NoSplash.splashFactory`・`splashColor: Colors.transparent` を設定）。
- **マルチプラットフォーム対応（モバイル / Windows デスクトップ）**:
  - Windows でのウィンドウ幅拡大時に UI が間延びしないよう、リストや設定フォームは中央寄せ＋最大幅（例：`maxWidth: 640〜720`）の制約を設ける。
  - ホバー・クリック操作とタッチ操作のどちらでも押しやすいタップ領域を確保する。

---

## 6. ディレクトリ・Widget 分割方針

[directory_architecture.md](directory_architecture.md) の Layer First 構成に従い、UI 層は以下の基準で分割する。

```text
lib/
├── router/
│   └── app_router.dart               # ルート定義（/devices, /devices/scan, /home, /settings）
├── layouts/
│   └── app_shell.dart                # 共通 Scaffold・AppBar・共通 BLE ステータスバナー
├── pages/
│   ├── devices/
│   │   ├── devices_page.dart         # 登録済み機器一覧画面
│   │   └── device_scan_page.dart     # BLE 機器検索画面
│   ├── home/
│   │   └── home_page.dart            # 接続中の時計ホーム画面
│   └── settings/
│       └── settings_page.dart        # アプリ設定画面
└── widgets/
    ├── ble/                          # BLE 共通 UI（状態バナー、エラーメッセージ変換、接続バッジ等）
    └── common/                       # 画面横断の汎用部品（確認ダイアログ、最大幅コンテナ等）
```

- 特定画面でしか使わない小さな部品は、まず該当 `pages/<feature>/` 内のプライベート Widget または同ディレクトリ内のファイルに置き、複数画面で再利用する段階になってから `widgets/` へ昇格させる。

---

## 7. 今後の検討事項

- サイバーパンク調のビジュアル演出（ネオン枠、グリッド背景、アニメーション等）の適用範囲と、アクセシビリティ（可読性・コントラスト）のバランス
- 壁紙設定の UI フロー（画像選択・プレビュー・削除）
- 時計本体のカスタム BLE 設定項目（時刻同期、輝度、表示モード等）の UI 構成
- 登録済み機器の並び替え・お気に入り・自動再接続オプションの要否
- バッテリー残量 `null` 時の表示表現の見直し（[ble_architecture.md](ble_architecture.md) の契約上、`bleBatteryLevelProvider` の `null` には「非対応」だけでなく「不正データ受信による購読継続中」も含まれるため、実機検証時に `--%` や「取得できません」等への表現調整を検討）
- `BleStatusBanner` の「復旧」ボタン（`recover()`）実行中のローディング／非活性表示の追加（二重実行自体は `BleController` の `_isRecovering` 排他で安全に防止済み）
