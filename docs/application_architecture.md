# KEIKO アプリ仕様書(2026-12-30)
## 1. 概要
BLE通信を利用し、時計本体の状態確認・設定変更・接続機器の管理を行うアプリケーション。
## 2. 使用技術
- Flutter：アプリケーション開発
- Riverpod：状態管理
- GoRouter：画面遷移・ルーティング
- universal_ble：BLE通信（モバイルに加え、開発・テスト用途のWindowsデスクトップ実行にも対応）
- SharedPreferences：データの永続化
## 3. 機能要件
### 機器管理
- 周辺のBLE機器の検索
- 機器への接続・切断
- 機器の登録・削除
- 登録名の変更
- 登録済み機器への再接続
#### 時計本体の管理
- 接続状態の確認
- バッテリー残量の取得（Bluetooth SIG 標準 Battery Service）
- デバイス情報の取得（Bluetooth SIG 標準 Device Information Service）
- 時計本体の設定取得・変更
- その他の機能は今後追記する
### アプリ設定
- カラーテーマの変更
- フォントの変更
- 壁紙の変更
## 4. UI・画面遷移
- 登録済みリスト（`/devices`）
- BLE機器検索画面（`/devices/scan`）
- 時計カスタマイズ・ホーム画面（`/home`）
- 設定画面（`/settings`）
- ライセンス画面（`/settings/licenses`）

画面構成・遷移および BLE 状態との連携詳細は [ui_architecture.md](ui_architecture.md) を参照。
## 5. 状態管理
Riverpodを利用し、アプリ内の状態を一元管理する。同一の情報を複数の変更可能な状態として保持しない。

| 管理対象 | Providerの採用方針 | `keepAlive` | 永続化 |
| --- | --- | --- | --- |
| アプリの外観設定（`themeControllerProvider`） | AsyncNotifierProvider | `true` | あり |
| 登録済み機器一覧（`registeredDevicesControllerProvider`） | AsyncNotifierProvider | `true` | あり |
| BLE操作・スキャン・接続・復旧状態（`BleController`） | NotifierProvider（単一状態機械） | `true` | なし |
| Bluetooth有効状態（`bleAvailabilityProvider`） | StreamProvider | `true` | なし |
| 現在の接続先の登録情報（`connectedRegisteredDeviceProvider`） | Provider（派生状態） | `false` | なし |
| バッテリー残量（`bleBatteryLevelProvider`） | StreamProvider | `false` | なし |
| デバイス情報（`bleDeviceInfoProvider`） | FutureProvider | `false` | なし |
| 時計本体の設定 | AsyncNotifierProvider | — | なし |

BLEのスキャン・接続・切断・復旧は単一の `BleController`（`bleControllerProvider`）で状態遷移表に基づき一元管理する。詳細は [ble_architecture.md](ble_architecture.md) を参照。
現在接続している機器の登録情報は、接続先IDと登録済み機器一覧から導出する。
## 6. データの永続化
SharedPreferencesを利用する。
- アプリの外観設定：キー・バリュー形式
- 登録済み機器一覧：JSONを文字列に変換して保存
  - Device ID
  - ユーザーが設定した登録名
- 接続状態やスキャン結果などの一時的な情報は保存しない。
永続化に伴う読み書き・変換処理はRepositoryに分離する。
## 7. ディレクトリ構成
責務単位で分割するLayer First方式を採用する。
```
lib/
├── main.dart
├── app.dart
├── router/          # ルーティング
├── layouts/         # 共通画面レイアウト
├── pages/           # 画面
├── widgets/         # 共通UI部品
├── providers/       # 状態管理
├── repositories/    # データの保存・取得
├── services/        # BLE通信・外部処理
└── models/          # データ構造
```
フロントエンド担当はlayouts, pages, widgetsを担当する

バックエンド担当者はそれ以外を担当する

## 8. 設計方針
- UIと状態管理、外部通信処理を分離する。
- UIはProviderを通じて状態を参照・変更する。
- 他の状態から算出できる情報は派生Providerを利用する。
- 各ディレクトリは必要に応じて機能単位で細分化する。
## 9. 今後の検討事項
- 時計固有のカスタム BLE 通信プロトコル・Characteristic の定義（Bluetooth SIG 標準の Battery / Device Information および汎用 GATT 基盤の設計は [ble_architecture.md](ble_architecture.md) を参照）
- デバイスの識別方法・再接続方法（OSごとのDevice ID形式やBLE挙動の差異を含む）
- 権限取得中の画面離脱・アプリバックグラウンド遷移
- 登録済みデバイスの再接続フロー
- iOS / Android / Windows実機でのタイムアウト値チューニング
- 時計本体の設定項目
- 壁紙設定の実装方針（ファイルアクセス・画像データの保存方法を含む）
- 各画面の詳細仕様
- 実機BLEテストの方針（iOS / Android / Windows PC での検証を含む）
