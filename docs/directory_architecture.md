# アプリ内ディレクトリ構成について

※ `*.g.dart`（`build_runner` による自動生成ファイル）は省略しています。

```text
lib/
├── main.dart                                # アプリの初期化・起動
├── app.dart                                 # アプリ全体の設定（テーマ・ルーター・常駐監視）
│
├── router/
│   └── app_router.dart                      # GoRouter のルート定義
│
├── layouts/
│   └── app_shell.dart                       # 共通画面レイアウト（AppBar 等）
│
├── pages/
│   ├── home/
│   │   └── home_page.dart                   # ホーム画面
│   ├── devices/
│   │   ├── devices_page.dart                # 機器一覧画面
│   │   └── device_scan_page.dart            # BLE機器検索画面
│   └── settings/
│       └── settings_page.dart               # 設定画面
│
├── widgets/
│   ├── ble/                                 # BLE 共通UI部品
│   │   ├── ble_connection_badge.dart        # 接続状態バッジ
│   │   ├── ble_error_messages.dart          # エラー・拒否理由の日本語メッセージ変換
│   │   └── ble_status_banner.dart           # Bluetooth状態・復旧案内バナー
│   └── common/                              # 画面横断の汎用UI部品
│       ├── confirm_dialog.dart              # 確認ダイアログ
│       ├── responsive_content.dart          # 最大幅制約・中央寄せコンテナ
│       └── text_input_dialog.dart           # テキスト入力ダイアログ
│
├── providers/
│   ├── di/
│   │   └── shared_preferences_provider.dart # SharedPreferences の DI 用 Provider
│   ├── ble/
│   │   ├── di/                              # BLE 系 DI 用 Provider
│   │   │   ├── ble_service_provider.dart                    # BleService の注入
│   │   │   ├── ble_timeouts_provider.dart                   # BleTimeouts の注入
│   │   │   └── registered_devices_repository_provider.dart  # RegisteredDevicesRepository の注入
│   │   ├── state/                           # 状態を持つ Provider（Notifier / Stream / Future）
│   │   │   ├── core/                        # BLE通信基盤
│   │   │   │   ├── ble_availability_provider.dart           # Bluetooth 有効状態の監視
│   │   │   │   └── ble_controller_provider.dart             # 単一状態機械（スキャン・接続・切断・復旧）
│   │   │   ├── gatt/                        # GATT関連 Provider
│   │   │   │   ├── ble_battery_level_provider.dart          # Battery Service (180F/2A19) 読み出し・購読
│   │   │   │   └── ble_device_info_provider.dart            # Device Information Service (180A) 読み出し
│   │   │   └── registry/                    # BLE機器の永続登録
│   │   │       └── registered_devices_provider.dart         # 登録済み機器一覧の状態管理・永続化
│   │   └── derived/                         # 複数 Provider を結合する派生 Provider
│   │       └── connected_registered_device_provider.dart    # 接続中の登録済み機器情報の導出
│   └── theme/
│       ├── di/
│       │   └── appearance_repository_provider.dart          # AppearanceRepository の注入
│       └── state/
│           └── theme_provider.dart                          # 外観設定（Appearance）の状態管理・永続化
│
├── repositories/
│   ├── ble/
│   │   └── registered_devices_repository.dart # 登録済み機器の永続化（SharedPreferences）
│   └── theme/
│       └── appearance_repository.dart       # 外観設定の永続化（SharedPreferences）
│
├── services/
│   └── ble_service.dart                     # universal_ble ラッパー（唯一の依存箇所）
│
└── models/
    ├── ble/
    │   ├── ble_availability_state.dart      # Bluetooth有効状態のenum
    │   ├── ble_characteristic_property.dart # GATT Characteristicプロパティenum
    │   ├── ble_connection_event.dart        # 接続変化イベントモデル（errorCode: BleErrorCode?）
    │   ├── ble_controller_state.dart        # 単一状態機械の統合状態モデル
    │   ├── ble_device_info.dart             # DISデバイス情報モデル・Battery/UTF-8デコーダ純粋関数
    │   ├── ble_error_code.dart              # アプリ独自エラーコードenum
    │   ├── ble_exception.dart               # BLE例外モデル（code: BleErrorCode）
    │   ├── ble_gatt_characteristic.dart     # GATT Characteristic独自モデル
    │   ├── ble_gatt_service.dart            # GATT Service独自モデル
    │   ├── ble_native_connection_state.dart # 実機接続状態enum
    │   ├── ble_phase.dart                   # 状態機械のフェーズenum
    │   ├── ble_scanned_device.dart          # スキャン検出機器モデル
    │   ├── ble_standard_uuids.dart          # Bluetooth SIG標準UUID定数・正規化/一致判定
    │   ├── ble_timeouts.dart                # タイムアウト設定モデル
    │   ├── ble_transition.dart              # 状態遷移表・ガード判定の純粋関数
    │   └── registered_device.dart           # 登録済み機器モデル
    └── theme/
        └── appearance.dart                  # 外観設定モデル（テーマモード・カラー・フォント）
```

|ディレクトリ|役割|
| --- | --- |
|router | 画面遷移・ルート定義
|layouts | 共通画面レイアウト
|pages | 画面単位のUI
|widgets | 再利用可能なUI部品
|providers | 状態管理・状態変更・派生状態
|repositories | データの保存・取得
|services | 外部通信・機器固有の処理
|models | データの構造定義