# BLE 基盤・状態機械設計ドキュメント

`universal_ble` を利用した BLE 通信と、`flutter_riverpod`（`riverpod_generator`）による単一状態機械（`BleController`）の設計をまとめます。

---

## 1. ディレクトリ構成と依存境界

### 厳守する依存境界
1. **`package:universal_ble/` の `import` は `lib/services/ble_service.dart`（および `test/services/ble_service_test.dart`）のみ**に限定する。
2. **`lib/` 配下の全ファイル（`ble_service.dart` を含む）で `package:universal_ble/` の `export` を禁止**する。
3. **`BleService` の公開 API は `dart:*` と `lib/models/ble/` の独自型のみ**に限定する。`PlatformException`（`package:flutter/services.dart`）・`TimeoutException`・`UniversalBleException.fromError(...)` の変換はすべて `BleService` 内に閉じ込める。
4. **`lib/models/ble/` および `lib/providers/ble/` では `package:flutter/services.dart` の `import` / `export` を禁止**する。
5. **`lib/` 内で `ble_service.dart` を直接 `import` および `BleService(...)` を生成できるのは `lib/providers/ble/di/ble_service_provider.dart` のみ**とする（`ble_controller_provider.dart` 等は `ble_service_provider.dart` のみを `import` し、`ref.read(bleServiceProvider)` の型推論で参照する）。

これらすべてを `test/architecture/ble_dependency_test.dart` で自動検証しています。

```text
lib/
├── models/
│   └── ble/
│       ├── ble_availability_state.dart      # Bluetooth有効状態のenum
│       ├── ble_connection_event.dart        # 接続変化イベントモデル（errorCode: BleErrorCode?）
│       ├── ble_controller_state.dart        # 単一状態機械の統合状態モデル
│       ├── ble_error_code.dart              # アプリ独自エラーコードenum
│       ├── ble_exception.dart               # BLE例外モデル（code: BleErrorCode）
│       ├── ble_native_connection_state.dart # 実機接続状態enum
│       ├── ble_phase.dart                   # 状態機械のフェーズenum
│       ├── ble_scanned_device.dart          # スキャン検出機器モデル
│       ├── ble_timeouts.dart                # タイムアウト設定モデル
│       └── ble_transition.dart              # 状態遷移表・ガード判定の純粋関数
├── services/
│   └── ble_service.dart                     # universal_ble ラッパー（唯一の依存箇所）
└── providers/
    └── ble/
        ├── di/                              # DI用 Provider
        │   ├── ble_service_provider.dart
        │   └── ble_timeouts_provider.dart
        ├── state/                           # 状態を持つ Provider（Notifier / Stream）
        │   ├── ble_availability_provider.dart
        │   └── ble_controller_provider.dart
        └── derived/                         # 複数 Provider を結合する派生 Provider（今後追加）
```

---

## 2. Model 層（`lib/models/ble/`）

UI・Provider が `universal_ble` や `PlatformException` に依存しないよう、すべてイミュータブルな独自型として定義しています。

### 主な型
- `BleErrorCode`: `permissionDenied` / `bluetoothUnavailable` / `connectionTimeout` / `operationTimeout` / `connectionFailed` / `deviceDisconnected` / `scanFailed` / `operationCancelled` / `unknown`
- `BleException`: `code: BleErrorCode`, `message: String`（`displayMessage` は `message.isNotEmpty ? message : code.name`）
- `BleConnectionEvent`: `deviceId: String`, `isConnected: bool`, `errorMessage: String?`, `errorCode: BleErrorCode?`
- `BleNativeConnectionState`: `connected` / `disconnected` / `connecting` / `disconnecting`
- `BleAvailabilityState`: `unknown` / `resetting` / `unsupported` / `unauthorized` / `poweredOff` / `poweredOn`
- `BlePhase`: `idle` / `startingScan` / `scanning` / `stoppingScan` / `connecting` / `connected` / `disconnecting` / `recoveryRequired`
- `BleTimeouts`（初期仮値・実機評価前）:
  - `startScan`: 5s
  - `stopScan`: 5s
  - `connect`: 10s
  - `disconnect`: 5s
  - `statusCheck`: 3s

### `BleControllerState`
| フィールド / ゲッター | 型 | 説明 |
| --- | --- | --- |
| `phase` | `BlePhase` | 現在の状態機械フェーズ（初期値 `idle`） |
| `devices` | `List<BleScannedDevice>` | 検出済み機器一覧（正規化済み `deviceId` で重複更新） |
| `hasScanned` | `bool` | スキャンを 1 回以上正常開始したか |
| `deviceId` | `String?` | 接続中または接続・切断・復旧対象の機器 ID |
| `error` | `BleException?` | 直近の失敗・切断エラー |
| `isBusy`（導出） | `bool` | `startingScan` / `stoppingScan` / `connecting` / `disconnecting` |
| `isScanning`（導出） | `bool` | `phase == BlePhase.scanning` |
| `isConnected`（導出） | `bool` | `phase == BlePhase.connected` |
| `needsRecovery`（導出） | `bool` | `phase == BlePhase.recoveryRequired` |

### 状態遷移表とガード判定（`evaluateBleTransition`）
アプリ側にユーザー操作 FIFO キューは設けず、処理中の新規操作は同期的に即時「拒否」します（予約・自動切替なし）。

#### ユーザー操作の遷移表
| 現在の `BlePhase` | `startScan` | `stopScan` | `connect` | `disconnect` | `recover` | `clearScannedDevices` |
| --- | --- | --- | --- | --- | --- | --- |
| `idle` | `startingScan` | noOp | `connecting` | noOp | noOp | 許可（`idle`） |
| `startingScan` | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) |
| `scanning` | noOp | `stoppingScan` | `connecting` ※ | noOp | noOp | 拒否 (`cannotClearWhileScanning`) |
| `stoppingScan` | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) |
| `connecting` | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) |
| `connected` | 拒否 (`cannotScanWhileConnected`) | noOp | 同一 ID: noOp / 別 ID: 拒否 | `disconnecting` | noOp | 許可（`connected`） |
| `disconnecting` | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) | 拒否 (`busy`) |
| `recoveryRequired` | 拒否 (`recoveryRequired`) | 拒否 (`recoveryRequired`) | 拒否 (`recoveryRequired`) | 拒否 (`recoveryRequired`) | 許可 | 拒否 (`recoveryRequired`) |

※ `scanning → connecting` は内部手順で `stopScan()` の成功を確認してから `connect()` を呼びます。途中で一瞬でも `idle` を公開しません。

#### ガード判定の優先順位
1. 状態遷移表チェック（要復旧 / 処理中 / 接続中スキャン不可 / 別 ID 接続不可 / noOp）
2. 入力チェック（`connect` の `deviceId` が `null`・空・空白のみなら `invalidDeviceId`）
3. Bluetooth 有効状態チェック（`startScan` / `connect` かつ `availability != null && availability != poweredOn` なら `bluetoothUnavailable`）

`stopScan` / `disconnect` / `recover` / `clearScannedDevices` は Bluetooth OFF で弾きません。

---

## 3. Service 層（`lib/services/ble_service.dart`）

`BleService` は純粋なネイティブ操作と型・例外・タイムアウト変換に専念します。権限確認や Bluetooth ON 事前チェックは状態機械（`BleController`）側で実行します。

| メソッド / プロパティ | 説明 |
| --- | --- |
| `availabilityStream` | `Stream<BleAvailabilityState>`（エラーは `BleException` 変換） |
| `scanStream` | `Stream<BleScannedDevice>`（エラーは `BleException` 変換） |
| `connectionChangeStream(deviceId)` | `Stream<BleConnectionEvent>`（`errorCode` は `BleErrorCode?`） |
| `ensurePermissions()` | 権限確認・未許可時要求（**`timeout` 引数なし＝タイムアウト対象外**） |
| `getAvailabilityState({timeout})` | Bluetooth 有効状態取得（超過時は `operationTimeout`） |
| `isScanning({timeout})` | 実機スキャン状態照会（超過時は `operationTimeout`） |
| `getConnectionState(deviceId, {timeout})` | 実機接続状態照会（超過時は `operationTimeout`） |
| `startScan({serviceUuids, skipDuplicates, timeout})` | スキャン開始（超過時は `operationTimeout`） |
| `stopScan({timeout})` | スキャン停止（超過時は `operationTimeout`） |
| `connect(deviceId, {timeout})` | 接続（超過時は `connectionTimeout`） |
| `disconnect(deviceId, {timeout})` | 切断（超過時は `operationTimeout`） |

### `universal_ble` 3.5.1 の挙動上の注意点
- `UniversalBle.startScan` / `stopScan` / `isScanning` / `getBluetoothAvailabilityState` は `timeout` 引数を持たないため、`BleService` 側で `.timeout(timeout)` を適用して `BleErrorCode.operationTimeout` へ変換しています。
- `UniversalBle.disconnect` は内部実装で例外を `catch` して握りつぶし正常終了する仕様のため、`BleController.disconnect()` は完了後に必ず `getConnectionState(deviceId, timeout: statusCheck)` を呼び実切断を確認します。

---

## 4. Provider 層（`lib/providers/ble/`）

| Provider | 配置 | `keepAlive` | 役割 |
| --- | --- | --- | --- |
| `bleServiceProvider` | `di/ble_service_provider.dart` | `true` | `BleService` 注入（テスト差し替え口） |
| `bleTimeoutsProvider` | `di/ble_timeouts_provider.dart` | `true` | `BleTimeouts` 注入（テスト時に短時間へ差し替え可能） |
| `bleControllerProvider` | `state/ble_controller_provider.dart` | `true` | 単一状態機械 `BleController`（スキャン・接続・切断・復旧を一元管理） |
| `bleAvailabilityProvider` | `state/ble_availability_provider.dart` | `false` | `BleAvailabilityState` の初期値と変化を `Stream` で監視 |

### `BleController` の設計要点
- **同期受付・ロック**: 全ユーザー操作メソッドは最初の `await` より前に `evaluateBleTransition` を呼び、許可時のみ同期的に遷移中フェーズへ更新する。拒否 / noOp 時は `state.error` を上書きせず即結果を返す。
- **例外を外へ投げない**: 実行時エラーはすべて内部捕捉して `state.error`（`BleException`）に記録する。
- **権限待ちのタイムアウト除外と順序**: `startScan` / `connect` ともに遷移中フェーズを確保したうえで `ensurePermissions()`（タイムアウトなし）→ `getAvailabilityState(timeout: statusCheck)` →（`connect` で元が `scanning` なら `stopScan`）→ 本体操作の順で実行する。
- **失敗・タイムアウト時の実機照会と復旧**:
  - `startScan` / `stopScan` 失敗・タイムアウト時は `isScanning()` を照会して整合を取る（`startScan` 失敗時に実機がスキャン中なら 1 回だけ `stopScan()` 後始末→再確認）。確認不能なら `recoveryRequired`。
  - `connect` 失敗・タイムアウト時は `getConnectionState(id)` を照会し、`connected` なら成功同期、`disconnected` なら `idle`、`connecting` / `disconnecting` 残存なら 1 回だけ `disconnect()` 後始末→再確認。確認不能なら `recoveryRequired`。
  - `disconnect` 完了後は必ず `getConnectionState(id)` で実切断を確認し、`connected` 継続なら監視を復元して `connected` + エラー、確認不能なら `recoveryRequired`。
  - `recover()` は `recoveryRequired` からのみ受理し（`_isRecovering` で二重起動防止）、`isScanning()` と `getConnectionState(id)` を照会・必要に応じて 1 回後始末して `idle` / `scanning` / `connected` へ復帰する（失敗時は `recoveryRequired` 維持）。自動リトライループは持たない。
- **外部イベント・`_operationId` による競合防止**:
  - ユーザー遷移表を通さない外部イベント専用ハンドラ（`scanStream` エラー時のネイティブ停止＋確認、`connectionChangeStream` エラー時の監視継続、OS 切断時の `idle` 遷移）を持つ。
  - `_operationId` と `_canContinue(opId)` により、古い非同期処理や破棄後のコールバックが新しい状態を上書きしない。

---

## 5. コード生成コマンド

```bash
dart run build_runner build --delete-conflicting-outputs
```

---

## 6. 次 Issue 以降へ送る事項

- UI 実装・画面連携（`devices_page.dart` の接続、ボタン無効化 UI、権限設定誘導、手動復旧 UI、画面離脱時のスキャン停止フック）
- 接続中の Bluetooth OFF 連動（`availabilityStream` の常時購読と状態機械の自動同期）
- 権限取得中の画面離脱・アプリバックグラウンド遷移
- タイムアウト後の遅延接続イベント・同一 ID 再試行の高度な競合ハンドリング
- 登録済みデバイスの永続化・再接続フロー
- iOS / Android / Windows 実機でのタイムアウト値チューニング
