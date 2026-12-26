# BLE 基盤・Provider 設計ドキュメント

`universal_ble` を利用した BLE 通信と、`flutter_riverpod`（`riverpod_generator`）による状態監視の実装構成をまとめます。

---

## 1. ディレクトリ構成と役割

- **`universal_ble` への依存は `lib/services/ble_service.dart` の 1 箇所だけに完全に閉じ込めています。**
- `BleService` が境界（変換レイヤー）となり、`universal_ble` の型・例外をすべて `lib/models/ble/` のアプリ独自モデルへ変換して返します。
- BLE 関連の Provider は `lib/providers/ble/` に機能単位でまとめ、内部をレビューしやすい役割（枠組み）ごとに分割しています。

```text
lib/
├── models/
│   └── ble/
│       ├── ble_availability_state.dart # Bluetooth有効状態のenum
│       ├── ble_connection_event.dart   # 接続変化イベントモデル
│       ├── ble_connection_state.dart   # 接続状態モデル
│       ├── ble_exception.dart          # BLE例外モデル
│       ├── ble_scan_state.dart         # スキャン状態モデル
│       └── ble_scanned_device.dart     # スキャン検出機器モデル
├── services/
│   └── ble_service.dart                # universal_ble ラッパー（唯一の依存箇所）
└── providers/
    └── ble/
        ├── di/                         # Service / Repository の注入用 Provider
        │   └── ble_service_provider.dart
        ├── state/                      # 状態を持つ Provider（Notifier / Stream）
        │   ├── ble_availability_provider.dart
        │   ├── ble_scan_provider.dart
        │   └── ble_connection_provider.dart
        └── derived/                    # 複数 Provider を結合する派生 Provider（今後追加）
```

### `providers/ble/` 内の分割方針
| サブディレクトリ | 役割 |
| --- | --- |
| `di/` | Service などの依存注入用 Provider。テスト時の `ProviderScope.overrides` の差し替え口になる |
| `state/` | 実際に状態を保持・監視する設計図（`Notifier` / `Stream`） |
| `derived/` | 複数の Provider を `ref.watch` で結合して算出する派生・ラッパー Provider（例：接続先の登録情報） |

---

## 2. Model 層（`lib/models/ble/`）

UI や Provider が `universal_ble` の型へ直接依存しないように、イミュータブルなモデルとして定義しています。

### `BleAvailabilityState`
- `enum BleAvailabilityState { unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn }`

### `BleScannedDevice`
| フィールド / ゲッター | 型 | 説明 |
| --- | --- | --- |
| `deviceId` | `String` | 機器の一意 ID（ネイティブ環境では小文字に正規化済み） |
| `name` | `String?` | アドバタイズ名（未取得時は `null`） |
| `rssi` | `int?` | 電波強度 |
| `services` | `List<String>` | 広告している Service UUID 一覧 |
| `displayName` | `String` | `name` が空でない場合は `name`、それ以外は `deviceId` を返す |

### `BleScanState`
| フィールド | 型 | 初期値 | 説明 |
| --- | --- | --- | --- |
| `devices` | `List<BleScannedDevice>` | `const []` | 検出済み機器一覧（同一 `deviceId` は最新情報で更新） |
| `isScanning` | `bool` | `false` | スキャン実行中かどうか |
| `hasScanned` | `bool` | `false` | スキャンを 1 回以上正常開始したか（未スキャンと 0 件の区別用） |
| `errorMessage` | `String?` | `null` | 権限拒否・Bluetooth OFF・スキャン失敗時のエラー内容 |

UI 側での表示分岐例：
- `!hasScanned && !isScanning`：未スキャン状態（スキャン開始を促す）
- `hasScanned && !isScanning && devices.isEmpty`：スキャン結果 0 件

### `BleConnectionEvent`
| フィールド | 型 | 説明 |
| --- | --- | --- |
| `deviceId` | `String` | 対象機器の ID |
| `isConnected` | `bool` | 接続完了なら `true`、切断なら `false` |
| `errorMessage` | `String?` | 切断・失敗時のエラーメッセージ |
| `errorCode` | `String?` | エラー分類コード |

### `BleConnectionStatus` / `BleConnectionState`
- `BleConnectionStatus`: `disconnected` / `connecting` / `connected` / `disconnecting`

| フィールド / ゲッター | 型 | 初期値 | 説明 |
| --- | --- | --- | --- |
| `status` | `BleConnectionStatus` | `disconnected` | 現在の接続ステータス |
| `deviceId` | `String?` | `null` | 接続中または接続試行中の機器 ID（切断時は `null`） |
| `errorMessage` | `String?` | `null` | 接続失敗・予期せぬ切断時のエラー内容 |
| `isConnected` | `bool` | `false` | `status == BleConnectionStatus.connected` |
| `isBusy` | `bool` | `false` | `connecting` または `disconnecting` |

### `BleException`
| フィールド / ゲッター | 型 | 説明 |
| --- | --- | --- |
| `code` | `String` | エラー分類コード（例：`bluetoothNotAvailable`, `connectionFailed`） |
| `message` | `String` | エラー詳細メッセージ（空文字可） |
| `displayMessage` | `String` | `message` が空でない場合は `message`、空なら `code` |

---

## 3. Service 層（`lib/services/ble_service.dart`）

`UniversalBle` の静的 API をラップし、外部通信・権限チェック・独自モデルへの変換を 1 箇所に集約しています。

### 権限チェック方針
- **SharedPreferences には権限状態を保存しない**（OS 設定で後から取り消される可能性があるため、`UniversalBle.hasPermissions()` を唯一の真実とする）。
- `startScan()` や `connect()` などの BLE 操作の入口で `ensurePermissions()` を実行し、未許可であれば `UniversalBle.requestPermissions()` で OS の許可ダイアログを表示する。
- Windows / Linux / Web では `hasPermissions()` は常に `true`、`requestPermissions()` は常に成功するため、OS 分岐なしで共通利用できる。

### 主な API
| メソッド / プロパティ | 役割 |
| --- | --- |
| `ensurePermissions()` | 権限を確認し、未許可なら要求する（拒否時は `BleException` を送出） |
| `getAvailabilityState()` | 現在の Bluetooth 有効状態（`BleAvailabilityState`）を取得 |
| `availabilityStream` | Bluetooth アダプタの ON/OFF 変化を監視する `Stream<BleAvailabilityState>` |
| `scanStream` | 検出機器を `BleScannedDevice` へ変換して流す `Stream<BleScannedDevice>` |
| `startScan({serviceUuids, skipDuplicates})` | 権限確認 → Bluetooth ON 確認 → スキャン開始 |
| `stopScan()` | スキャン停止 |
| `connectionChangeStream(deviceId)` | 指定機器の接続・切断イベントを流す `Stream<BleConnectionEvent>` |
| `connect(deviceId)` | 権限確認 → 指定機器へ接続 |
| `disconnect(deviceId)` | 指定機器から切断 |

---

## 4. Provider 層（`lib/providers/ble/`）

すべて `riverpod_generator`（`@riverpod` / `@Riverpod(keepAlive: true)`）で定義しており、`universal_ble` へは一切依存しません。

| Provider | 配置 | 生成元 | `keepAlive` | 役割 |
| --- | --- | --- | --- | --- |
| `bleServiceProvider` | `di/ble_service_provider.dart` | `bleService` | `true` | `BleService` インスタンスを提供（テスト差し替え口） |
| `bleAvailabilityProvider` | `state/ble_availability_provider.dart` | `bleAvailability` | `false` | `BleAvailabilityState` の初期値と変化を `Stream` で監視 |
| `bleScanProvider` | `state/ble_scan_provider.dart` | `BleScan` | `false` | スキャン結果・実行状態・`hasScanned` の管理と `startScan()` / `stopScan()` / `clear()` |
| `bleConnectionProvider` | `state/ble_connection_provider.dart` | `BleConnection` | `true` | 接続状態と接続先 `deviceId` の管理、`connect()` / `disconnect()`、予期せぬ切断の監視 |

### ライフサイクル・リソース管理
- `bleScanProvider`：画面離脱などで破棄される際に `ref.onDispose` で `_scanSubscription` の有無を判定し、購読解除と `stopScan()` を実行します。
- `bleConnectionProvider`：画面遷移後も接続状態を維持するため `keepAlive: true` とし、`ref.onDispose` で接続監視の購読を解除します。
- 非同期処理の完了後は `ref.mounted` を確認してから `state` を更新します。

### UI からの利用例
```dart
// 状態の監視
final availability = ref.watch(bleAvailabilityProvider);
final scanState = ref.watch(bleScanProvider);
final connectionState = ref.watch(bleConnectionProvider);

// 操作の呼び出し
await ref.read(bleScanProvider.notifier).startScan();
await ref.read(bleScanProvider.notifier).stopScan();
await ref.read(bleConnectionProvider.notifier).connect(device.deviceId);
await ref.read(bleConnectionProvider.notifier).disconnect();
```

---

## 5. コード生成コマンド

Provider を追加・変更した場合は、以下のコマンドで `*.g.dart` を再生成します。

```bash
# 1回だけ生成
dart run build_runner build

# 変更を監視して自動生成
dart run build_runner watch
```
