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
│       ├── ble_characteristic_property.dart # GATT Characteristicプロパティenum
│       ├── ble_connection_event.dart        # 接続変化イベントモデル（errorCode: BleErrorCode?）
│       ├── ble_controller_state.dart        # 単一状態機械の統合状態モデル
│       ├── ble_device_info.dart             # DISデバイス情報モデル・Battery/UTF-8デコーダ純粋関数
│       ├── ble_error_code.dart              # アプリ独自エラーコードenum
│       ├── ble_exception.dart               # BLE例外モデル（code: BleErrorCode）
│       ├── ble_gatt_characteristic.dart     # GATT Characteristic独自モデル
│       ├── ble_gatt_service.dart            # GATT Service独自モデル
│       ├── ble_native_connection_state.dart # 実機接続状態enum
│       ├── ble_phase.dart                   # 状態機械のフェーズenum
│       ├── ble_scanned_device.dart          # スキャン検出機器モデル
│       ├── ble_standard_uuids.dart          # Bluetooth SIG標準UUID定数・正規化/一致判定
│       ├── ble_timeouts.dart                # タイムアウト設定モデル
│       ├── ble_transition.dart              # 状態遷移表・ガード判定の純粋関数
│       └── registered_device.dart           # 登録済み機器モデル
├── services/
│   └── ble_service.dart                     # universal_ble ラッパー（唯一の依存箇所）
└── providers/
    └── ble/
        ├── di/                              # DI用 Provider
        │   ├── ble_service_provider.dart
        │   ├── ble_timeouts_provider.dart
        │   └── registered_devices_repository_provider.dart
        ├── state/                           # 状態を持つ Provider（Notifier / Stream / Future）
        │   ├── core/                        # BLE通信基盤
        │   │   ├── ble_availability_provider.dart
        │   │   └── ble_controller_provider.dart
        │   ├── gatt/                        # GATT関連 Provider
        │   │   ├── ble_battery_level_provider.dart
        │   │   └── ble_device_info_provider.dart
        │   └── registry/                    # BLE機器の永続登録
        │       └── registered_devices_provider.dart
        └── derived/                         # 複数 Provider を結合する派生 Provider
            └── connected_registered_device_provider.dart
```

---

## 2. Model 層（`lib/models/ble/`）

UI・Provider が `universal_ble` や `PlatformException` に依存しないよう、すべてイミュータブルな独自型として定義しています。

### 主な型
- `BleErrorCode`: `permissionDenied` / `bluetoothUnavailable` / `connectionTimeout` / `operationTimeout` / `connectionFailed` / `deviceDisconnected` / `scanFailed` / `operationCancelled` / `serviceNotFound` / `characteristicNotFound` / `notSupported` / `readFailed` / `writeFailed` / `invalidArgument` / `unknown`
- `BleException`: `code: BleErrorCode`, `message: String`（`displayMessage` は `message.isNotEmpty ? message : code.name`）
- `BleConnectionEvent`: `deviceId: String`, `isConnected: bool`, `errorMessage: String?`, `errorCode: BleErrorCode?`
- `BleNativeConnectionState`: `connected` / `disconnected` / `connecting` / `disconnecting`
- `BleAvailabilityState`: `unknown` / `resetting` / `unsupported` / `unauthorized` / `poweredOff` / `poweredOn`
- `BleCharacteristicProperty`: `broadcast` / `read` / `writeWithoutResponse` / `write` / `notify` / `indicate` / `authenticatedSignedWrites` / `extendedProperties`
- `BleGattCharacteristic`: `uuid: String`（小文字正規化）, `properties: List<BleCharacteristicProperty>`（不変リスト）
- `BleGattService`: `uuid: String`（小文字正規化）, `characteristics: List<BleGattCharacteristic>`（不変リスト）
- `BlePhase`: `idle` / `startingScan` / `scanning` / `stoppingScan` / `connecting` / `connected` / `disconnecting` / `recoveryRequired`
- `BleTimeouts`（初期仮値・実機評価前）:
  - `startScan`: 5s（`startScan` API 応答待ちタイムアウト）
  - `stopScan`: 5s（`stopScan` API 応答待ちタイムアウト）
  - `scanDuration`: 30s（`BlePhase.scanning` 継続時間の自動停止上限）
  - `connect`: 10s
  - `disconnect`: 5s
  - `statusCheck`: 3s
  - `discoverServices`: 10s
  - `gattOperation`: 5s（Read / Write / Subscribe / Unsubscribe 共通）

### `BleErrorCode` の設計方針と将来拡張メモ
- **設計方針**: `universal_ble` 側の `UniversalBleErrorCode`（62 種）を、アプリ層・UI 層が判断に使う粒度へ集約した独自 enum `BleErrorCode`（15 種）にマッピングし、デバッグ用の詳細文言は `BleException.message` に保持する。
- **将来さらに細かく分割・拡張する場合の検討ポイント**:
  - **一時的なビジー系**（`writeRequestBusy` / `operationInProgress`）：連続書き込み時の自動リトライが必要になった場合に分離を検討。
  - **通信失敗と属性・権限不可の区別**（`readFailed` / `writeFailed` と `readNotPermitted` / `writeNotPermitted`）：リトライ可否をコード上で自動判別したい場合に分離を検討。
  - **ペアリング・認証・暗号化系**（`insufficientAuthentication` / `insufficientEncryption` / `authenticationFailure` 等）：ペアリング必須の時計設定 Characteristic を扱う場合に、専用コード追加または `permissionDenied` へのマッピングを検討。
  - **元 `message` が空の `unknown` エラー**：ログで元コードを追いやすくしたい場合は、空メッセージ時に元の `UniversalBleErrorCode` 名を補完する対応を検討。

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
| `discoverServices(deviceId, {timeout})` | 接続済み機器の GATT Service / Characteristic 一覧を取得（超過時は `operationTimeout`） |
| `readCharacteristic(deviceId, serviceUuid, characteristicUuid, {timeout})` | Characteristic 値の Read（`Future<Uint8List>`、超過時は `operationTimeout`） |
| `writeCharacteristic(deviceId, serviceUuid, characteristicUuid, value, {withoutResponse, timeout})` | Characteristic 値の Write（Response あり/なし切替対応、超過時は `operationTimeout`） |
| `subscribeNotifications(deviceId, serviceUuid, characteristicUuid, {timeout})` | Notify の購読開始（超過時は `operationTimeout`） |
| `subscribeIndications(deviceId, serviceUuid, characteristicUuid, {timeout})` | Indicate の購読開始（超過時は `operationTimeout`） |
| `unsubscribeCharacteristic(deviceId, serviceUuid, characteristicUuid, {timeout})` | Notify / Indicate の購読解除（超過時は `operationTimeout`） |
| `characteristicValueStream(deviceId, characteristicUuid, {serviceUuid})` | Notify / Indicate で届く値変化ストリーム（`Stream<Uint8List>`、`BleException` 変換済み） |

### `universal_ble` 3.5.1 の挙動上の注意点
- `UniversalBle.startScan` / `stopScan` / `isScanning` / `getBluetoothAvailabilityState` は `timeout` 引数を持たないため、`BleService` 側で `.timeout(timeout)` を適用して `BleErrorCode.operationTimeout` へ変換しています。
- `UniversalBle.disconnect` は内部実装で例外を `catch` して握りつぶし正常終了する仕様のため、`BleController.disconnect()` は完了後に必ず `getConnectionState(deviceId, timeout: statusCheck)` を呼び実切断を確認します。
- Android 実装では Bluetooth OFF 時に `UniversalBle.stopScan()` が `BLUETOOTH_NOT_ENABLED` を throw するため、Bluetooth 無効化イベント受信時のハンドラでは `stopScan()` や実機状態確認を呼ばず、購読解除・タイマー停止のうえで即 `BlePhase.idle` へ遷移させます。

---

## 4. Provider 層（`lib/providers/ble/`）

| Provider | 配置 | `keepAlive` | 役割 |
| --- | --- | --- | --- |
| `bleServiceProvider` | `di/ble_service_provider.dart` | `true` | `BleService` 注入（テスト差し替え口） |
| `bleTimeoutsProvider` | `di/ble_timeouts_provider.dart` | `true` | `BleTimeouts` 注入（テスト時に短時間へ差し替え可能） |
| `bleControllerProvider` | `state/core/ble_controller_provider.dart` | `true` | 単一状態機械 `BleController`（スキャン・接続・切断・復旧を一元管理） |
| `bleAvailabilityProvider` | `state/core/ble_availability_provider.dart` | `true` | `BleAvailabilityState` の初回取得（`statusCheck` タイムアウト付き）と継続監視（`AsyncError` 時は `ref.invalidate` で再取得） |
| `bleBatteryLevelProvider` | `state/gatt/ble_battery_level_provider.dart` | `false` | Battery Service (`180F` / `2A19`) の初回 Read および Notify / Indicate 購読 |
| `bleDeviceInfoProvider` | `state/gatt/ble_device_info_provider.dart` | `false` | Device Information Service (`180A`) の標準 Characteristic 読み出し |

### `BleController` の設計要点
- **同期受付・ロック**: 全ユーザー操作メソッドは最初の `await` より前に `evaluateBleTransition` を呼び、許可時のみ同期的に遷移中フェーズへ更新する。拒否 / noOp 時は `state.error` を上書きせず即結果を返す。
- **例外を外へ投げない**: 実行時エラーはすべて内部捕捉して `state.error`（`BleException`）に記録する。
- **権限待ちのタイムアウト除外と順序**: `startScan` / `connect` ともに遷移中フェーズを確保したうえで `ensurePermissions()`（タイムアウトなし）→ `getAvailabilityState(timeout: statusCheck)` →（`connect` で元が `scanning` なら `stopScan`）→ 本体操作の順で実行する。
- **遷移中イベントの一時バッファ保持**:
  - `startingScan` 中に届いた検出機器は `_pendingScanDevices` に正規化 ID で重複更新しながら蓄積し、`startScan()` 成功時に `state.devices` へ一括反映、失敗時は破棄する。
  - `startingScan` 中の `scanStream` エラーは `_pendingScanError` に記録して購読解除・バッファ破棄し、`startScan()` 完了後に必ず停止＋実機確認へ合流させる（`connecting` 中の OS 切断も同様に `_pendingConnectDisconnectError` 経由で `connect()` 完了後に後始末＋`idle` へ合流させる）。
- **単一 in-flight スロット（`_inFlightOp`）とタイムアウト時の自動後始末＆自動復帰（方式 1）**:
  - `startScan` / `stopScan` / `connect` / `disconnect` のネイティブ呼び出しはすべて `_runNativeOp()` を通す。`BleService` には `timeout` を渡さず元 `Future` の参照を `_inFlightOp` に保持し、Controller 側の `Timer` でタイムアウト判定する。
  - **明示的な失敗**（元処理が終了済み）では、従来どおり直後に `isScanning()` / `getConnectionState()` を照会して整合させる（`startScan` 失敗時に実機がスキャン中なら 1 回 `stopScan()`、`connect` 失敗時に中間状態なら 1 回 `disconnect()`、確認不能なら `recoveryRequired`）。
  - **タイムアウト**（元処理が未完了）では、その瞬間のスナップショットで定常状態（`idle` / `scanning` / `connected`）へ戻さず、**必ず `recoveryRequired` に留めて後続の通常操作をブロックする**。
  - 保留中の元 `Future` が遅れて完了（settle）すると、共通ハンドラが自動起動して不要な副作用を 1 回だけ後始末（遅れた `startScan` なら `stopScan`、遅れた `connect` なら `disconnect`）し、実機状態を再確認して整合できたら **`state.error`（タイムアウト理由）を保持したまま自動で定常状態へ復帰する**（後始末・確認に失敗した場合やタイムアウトした場合は `recoveryRequired` を維持）。
  - `recover()` は `recoveryRequired` からのみ受理し（`_isRecovering` で二重起動防止）、未完了の `_inFlightOp` があれば `timeouts.statusCheck` の有限時間だけ待機する。期限内に完了しなければ `recoveryRequired` を維持し、完了すれば同じ共通整合処理で二重後始末なしに `clearError: true` で復帰する。自動リトライループは持たない。
- **スキャン継続時間の自動停止タイマー（`_scanDurationTimer`）**:
  - `BlePhase.scanning` に遷移・復帰する経路（`startScan()` 成功、手動 `stopScan()` 失敗復帰、`connect()` 事前失敗復帰、`recover()` 復帰）で、`BleTimeouts.scanDuration`（初期仮値 30s）のタイマーを現在の `opId` と紐づけて開始する。
  - タイマー発火時は `_canContinue(opId) && state.phase == BlePhase.scanning` を満たす場合のみ内部の `_stopScan(isAutoStop: true)` を 1 回実行し、既存の単一状態機械・単一 `_inFlightOp` に合流する（自動停止成功時は `BlePhase.idle`、`error: null`）。
  - 自動停止由来の `stopScan()` が失敗またはタイムアウト後の遅延失敗で `BlePhase.scanning` に復帰した場合は、無限自動リトライループを防ぐためタイマーを再始動しない。
  - 状態更新ヘルパー `_setState()` が `phase != BlePhase.scanning` への遷移時に自動でタイマーをキャンセルし、`ref.onDispose()` でも確実にキャンセルする（`scanning` 中のデバイス追加や拒否・noOp 操作ではキャンセルしない）。
- **Bluetooth 有効状態（`bleAvailabilityProvider`）との一方向連動**:
  - 観測層（`bleAvailabilityProvider`, `keepAlive: true`）と操作層（`BleController`）の責務を分離し、`BleController.build()` から `ref.listen(bleAvailabilityProvider, ...)` で一方向購読する。さらに、Riverpod 3 の自動 Pause によって画面遷移中に購読が休止しないよう、常駐ルートである `lib/app.dart`（`App.build`）で `ref.listen(bleControllerProvider, (_, _) {});` を行う。
  - `bleAvailabilityProvider` は `StreamController` を用いて初回 `getAvailabilityState(timeout: timeouts.statusCheck)` を呼ぶ**前に** `availabilityStream` の購読を開始し、初回取得待ち中に届いた新イベントを取りこぼさず優先送出する。初回取得がタイムアウト等で失敗した場合は `AsyncError(BleException(operationTimeout))` となり、`ref.invalidate(bleAvailabilityProvider)` で再取得・再購読できる。
  - `BleController` の `startScan()` / `connect()` 事前チェックで `getAvailabilityState()` が成功した際、`bleAvailabilityProvider` が `AsyncError` 状態であれば `ref.invalidate(bleAvailabilityProvider)` を呼んで観測層を自動復帰させる。
  - 無効化トリガーは `poweredOff` / `unauthorized` / `unsupported` / `resetting` とし、`poweredOn` / `unknown` / `AsyncLoading` / `AsyncError` および `BlePhase.idle` / `BlePhase.recoveryRequired` 中の変化は無視して `state.error` を上書きしない。
  - エラーコードは `unauthorized` を `BleErrorCode.permissionDenied`、それ以外の非 `poweredOn` を `BleErrorCode.bluetoothUnavailable` に統一する（`startScan` / `connect` の事前チェックと共通化）。
  - `scanning` / `connected` 中に無効化イベントを受けた場合、`universal_ble` 3.5.1 の Android 実装では Bluetooth OFF 時に `stopScan()` が `BLUETOOTH_NOT_ENABLED` を throw する（また実機状態確認も失敗・タイムアウトして不要な `recoveryRequired` を招く）ため、ネイティブ停止や実機状態確認を呼ばず、ストリーム購読解除・スキャンタイマー停止のうえで即 `BlePhase.idle`（`connected` 時は `clearDeviceId: true`）へ遷移する。
  - 遷移中フェーズ（`startingScan` / `connecting` / `stoppingScan` / `disconnecting`）に無効化イベントを受けた場合は、単一 `_inFlightOp` スロットの不変条件を守るため `_pendingAvailabilityError` に保留し、進行中の処理完了時に `BlePhase.idle` へ合流させる（ネイティブ操作がタイムアウトした場合のみ従来どおり `recoveryRequired` へ遷移）。
- **外部イベント・`_operationId` による競合防止**:
  - ユーザー遷移表を通さない外部イベント専用ハンドラ（`scanStream` エラー時の停止＋確認、`connectionChangeStream` エラー時の監視継続、OS 切断時の `idle` 遷移）を持つ。
  - `_operationId` と `_canContinue(opId)` により、古い非同期処理や破棄後のコールバックが新しい状態を上書きしない。

### アーキテクチャ決定理由（なぜ単一状態機械＋単一 in-flight スロット＋方式 1 を採用したか）
1. **`BlePhase` 1 つだけで 3 つの意味を兼用したときの 2 つの衝突**
   - BLE 操作では「A: UI 表示・ユーザー操作ロック」「B: OS に渡したネイティブ処理の完了有無（in-flight）」「C: 購読済み Stream イベントの受信可否」が本来別々に存在する。
   - **衝突 1（A ↔ C）**: `startingScan` ロックをそのまま Stream 受信条件に流用すると、Future 完了より先に届いた検出機器やエラーを破棄してしまう（特に `skipDuplicates: true` では再通知されない）。
   - **衝突 2（A ↔ B）**: Dart の `Future.timeout()` はネイティブ処理を取り消さないため、元 `Future` の参照を捨てて直後のスナップショットだけで `idle` / `scanning` / `connected` に戻すと、遅延完了した裏の操作が実機とアプリの状態を乖離させ、さらに後続操作と衝突する。
2. **旧設計（複数キュー・割り込み許可・デッドロック）への逆戻りではない理由**
   - `_inFlightOp` と `_pendingScanDevices` 等の導入は「状態機械やキューの複数分割」ではなく、**単一の拡張状態機械（EFSM）が直前の処理 1 本の完了有無と遷移中イベントを記憶するための private 変数**にすぎない。
   - 構造上の不変条件：
     - 状態機械の所有者は `BleController` **1 つ**、公開フェーズは `BlePhase` 8 値・遷移表は `evaluateBleTransition` **1 つ**のまま。
     - ユーザー操作 FIFO キューは **0 個**（処理中・`recoveryRequired` 中は同期的に即時拒否し、割り込みや予約を持たない）。
     - 同時に追跡されるネイティブ操作は **常に最大 1 個（`_inFlightOp` は長さ 1 のスロット）**。
     - 待ち関係は完全に一方向（ユーザー操作は待たない、遅延完了の後始末は公開入口を通らず `bleService` を直接 1 回呼ぶ、`recover()` の待機も `statusCheck` で有限打ち切り）のため、**循環待ちによるデッドロックは原理的に発生しない**。
   - `isScanning()` / `getConnectionState()` は「その瞬間のスナップショット」しか返せないため、「裏の未完了操作 B が本当に終わったこと」を追跡して初めて「実機状態の検査結果が確定値である」という前提が成立する。
3. **遅延完了時の復帰方針として方式 1（自動後始末＋自動復帰）を選んだ理由**
   - 方式 2（自動後始末のみ、復帰は手動 `recover()` 専用）と比べても、「未完了中は `recoveryRequired` でロックする」「不要な開始・接続を 1 回後始末する」「後始末失敗時は `recoveryRequired` に留める」という安全保証は同一である。
   - そのうえで、① モバイル実機で起きやすい数秒の一時遅延のたびに手動復旧ボタンを押させずに済むこと、② 停止・切断の遅延完了ではユーザーの意図どおり自動で `idle` に着地できること、③ 自動復帰時も `state.error`（`operationTimeout` / `connectionTimeout`）を保持すれば異常発生の事実は UI へ伝えられること、④ 手動 `recover()` と遅延完了が同じ整合ヘルパー（`_isRecovering` 排他）へ合流するため実装の複雑さも小さいことから方式 1 を採用した。

---

## 5. GATT 通信基盤・Bluetooth SIG 標準プロファイル設計

時計本体とのデータ送受信および将来のカスタム Characteristic 追加に備え、`universal_ble` と密結合にならない汎用 GATT 通信基盤（Step 1・実装済み）の上に、Bluetooth SIG 標準プロファイル（Battery Service / Device Information Service）の基本的な読み出し構成（Step 2・実装済み）を載せています。

### 5.1 汎用 GATT 通信基盤（Step 1・実装済み）

#### 依存境界の維持
- `universal_ble` 側の GATT 型（`BleService`, `BleCharacteristic`, `CharacteristicProperty`, `UniversalBleErrorCode`）はすべて `lib/services/ble_service.dart` 内に閉じ込める。
- `universal_ble` にも同名の `BleService` クラスが存在するため、`lib/services/ble_service.dart` では `hide BleService` または名前空間エイリアスを用いて衝突を回避し、外部にはアプリ独自型と `dart:typed_data` の `Uint8List` のみを公開する。

#### Model 層（`lib/models/ble/`）
- `BleCharacteristicProperty`（enum）: `broadcast` / `read` / `writeWithoutResponse` / `write` / `notify` / `indicate` / `authenticatedSignedWrites` / `extendedProperties`
- `BleGattCharacteristic`: `uuid: String`（小文字正規化）, `properties: List<BleCharacteristicProperty>`（不変リスト）
- `BleGattService`: `uuid: String`（小文字正規化）, `characteristics: List<BleGattCharacteristic>`（不変リスト）
- `BleErrorCode` の GATT 系エラーコード: `serviceNotFound` / `characteristicNotFound` / `notSupported` / `readFailed` / `writeFailed` / `invalidArgument` 等を `BleService._mapErrorCode` で `UniversalBleErrorCode` からマッピングする。
- `BleTimeouts` の GATT タイムアウト（初期仮値・実機評価前）:
  - `discoverServices`: 10s
  - `gattOperation`: 5s（Read / Write / Subscribe / Unsubscribe 共通）

#### `BleService` の GATT 公開 API
すべて既存の `_guard` / `_guardStream` を経由し、`PlatformException`・`TimeoutException`・`UniversalBleException` を `BleException` へ変換する。

| メソッド | 戻り値 | 説明 |
| --- | --- | --- |
| `discoverServices(deviceId, {timeout})` | `Future<List<BleGattService>>` | 接続済み機器の GATT Service / Characteristic 一覧を取得 |
| `readCharacteristic(deviceId, serviceUuid, characteristicUuid, {timeout})` | `Future<Uint8List>` | Characteristic 値の Read |
| `writeCharacteristic(deviceId, serviceUuid, characteristicUuid, Uint8List value, {bool withoutResponse = false, timeout})` | `Future<void>` | Characteristic 値の Write（Response あり/なし切替対応） |
| `subscribeNotifications(deviceId, serviceUuid, characteristicUuid, {timeout})` | `Future<void>` | Notify の購読開始 |
| `subscribeIndications(deviceId, serviceUuid, characteristicUuid, {timeout})` | `Future<void>` | Indicate の購読開始 |
| `unsubscribeCharacteristic(deviceId, serviceUuid, characteristicUuid, {timeout})` | `Future<void>` | Notify / Indicate の購読解除 |
| `characteristicValueStream(deviceId, characteristicUuid, {String? serviceUuid})` | `Stream<Uint8List>` | Notify / Indicate で届く値変化ストリーム（`BleException` 変換済み） |

#### `universal_ble` 3.5.1 の GATT 挙動上の注意点
- UUID 比較時は 16bit 短縮形（例: `180f`）と 128bit フル UUID（例: `0000180f-0000-1000-8000-00805f9b34fb`）の表記揺れを正規化ヘルパーで吸収する。
- Write のペイロード長は Bluetooth Core 仕様上最大 512 bytes（超過時は `invalidAttributeLength`）。
- iOS / macOS では `read()` 実行時にも `characteristicValueStream` へ同一値が流れる仕様のため、購読側で重複値を受け取っても破綻しない設計とする。
- 切断時に OS / `universal_ble` 側の購読状態はリセットされるが、Provider 側でも接続解除・`ref.onDispose` 時に確実に `StreamSubscription` 解除と `unsubscribe`（接続中のみ・失敗は無視可）を行う。

---

### 5.2 Bluetooth SIG 標準プロファイルの基本読み出し構成（Step 2・実装済み）

ハードウェア（時計本体）の独自仕様が未確定の段階でも合流しやすいよう、Bluetooth SIG 標準の **Battery Service (`180F`)** と **Device Information Service (`180A`)** を最小かつ拡張しやすい構成で読み出せるようにしています。

#### 標準 UUID 定数・パーサ（`lib/models/ble/`）
- `ble_standard_uuids.dart`:
  - **Battery Service**: Service `180f` / Battery Level `2a19`
  - **Device Information Service**: Service `180a`
    - Manufacturer Name String (`2a29`)
    - Model Number String (`2a24`)
    - Serial Number String (`2a25`)
    - Hardware Revision String (`2a27`)
    - Firmware Revision String (`2a26`)
    - Software Revision String (`2a28`)
  - 16bit / 32bit 短縮 UUID と 128bit フル UUID の正規化・一致判定ユーティリティ（`normalizeUuid` / `isSameUuid`）を含む。
- `ble_device_info.dart`:
  - `BleDeviceInfo`（全フィールド `String?` のイミュータブルモデル）：デバイスが公開している項目だけを格納し、未実装の項目は `null` とする。
  - デコード純粋関数：
    - `decodeBleBatteryLevel`: `Uint8List` 先頭 1 byte（`0..100`）を `int?` へ変換。空配列や 100 超過の不正値は例外にせず `null` を返す（`StreamProvider<int?>` で無効データ受信時にストリームをエラー終了させず購読を継続し、UI 側で `--%` 等として表示する前提）。
    - `decodeBleUtf8String`: `Uint8List` を UTF-8 デコード（`allowMalformed: true`）し、末尾の NUL 終端（`\x00`）と余分な空白を除去して空なら `null`。

#### Provider 層（`lib/providers/ble/state/gatt/`）
いずれも `bleControllerProvider` の接続状態（`phase == BlePhase.connected` かつ `deviceId != null`）を監視し、未接続時は通信を行わず `null` を返す（`keepAlive: false`、`retry` 無効）。

| Provider | 種類 | 動作方針 |
| --- | --- | --- |
| `bleBatteryLevelProvider` | `StreamProvider<int?>` | 接続時に `discoverServices` で `180f` / `2a19` を確認。存在しない場合は `null` を返して終了。`read` 対応なら初回値を取得して送出し、`notify`（または `indicate`）対応なら `characteristicValueStream` を購読して `subscribeNotifications`（または `subscribeIndications`）を開始する。不正値は `null` として送出し購読を継続。切断・破棄時に購読解除（接続中の破棄時は `unsubscribeCharacteristic` も実行）する。 |
| `bleDeviceInfoProvider` | `FutureProvider<BleDeviceInfo?>` | 接続時に `discoverServices` で `180a` を確認。存在しない場合は `null`。公開されている標準 Characteristic のうち `read` プロパティを持つもののみ順に Read して `BleDeviceInfo` を構築する。部分成功を許容し、個別項目の失敗（`readFailed` / `notSupported` / `characteristicNotFound` / `operationTimeout` 等）はその項目のみ `null` にフォールバックして続行し、接続そのものの破綻（`deviceDisconnected` / `bluetoothUnavailable` / `permissionDenied`）はその場で打ち切って `AsyncError` とする。 |

#### CCCD 購読の所有権管理と解除クリーンアップ（`keepAlive` 保管庫）
- `bleBatteryLevelProvider`（`keepAlive: false`）は UI の画面遷移や `ref.invalidate` によって破棄・再生成されるため、CCCD 変更・復元（`subscribe` / `unsubscribe`）の責任を UI ライフサイクルから分離し、`ProviderContainer` ごとに生存する `keepAlive` 相当の内部保管庫（`_batterySubscriptionRegistryProvider`）を `lib/providers/ble/state/gatt/ble_battery_level_provider.dart` に設けています。
- 保管庫は正規化した `(deviceId, serviceUuid, characteristicUuid)` キー単位で「アクティブな世代所有権トークン」と「進行中の `unsubscribe`（`Future`）」を管理し、旧世代の遅延 `subscribe` 完了による新世代購読の上書き解除を防ぎつつ、先行する `unsubscribe` の完了を待ってから新世代の `subscribe` を実行します。
- 今後、Notify / Indicate 等で CCCD を書き換える他サービスが増えた場合も、同様にサービスごとに独立した `keepAlive` 管理 Provider を用意する方針とします。

#### 並行 GATT 読み出しに関する前提と制約
- 現状は GATT 操作の直列化キューや `discoverServices` 結果の共有キャッシュを持たないため、同一画面等で複数の GATT Provider（例：`bleBatteryLevelProvider` と `bleDeviceInfoProvider`）を同時に購読した場合、OS / 端末（特に Android の `BluetoothGatt`）によっては片方がビジー／失敗して値を受け取れないことがある。
- これらの読み出し処理は Write を伴わず冪等であるためデバイス状態やアプリ状態は壊れず、再読み込み（`ref.invalidate` 等）で復帰可能とする。実機検証で問題が確認された段階で、`discoverServices` 結果の共有や GATT 操作の直列化キューの導入を検討する。

将来的に時計固有のカスタム Service / Characteristic が確定した場合は、Step 1 の汎用 GATT API をそのまま利用して時計設定用 Provider を追加する。

---

## 6. コード生成コマンド

```bash
dart run build_runner build --delete-conflicting-outputs
```

---

## 7. 次 Issue 以降へ送る事項

- 時計固有のカスタム BLE プロトコル・Characteristic 定義と時計本体設定 Provider
- 複数 GATT Provider 同時購読時の対策検討（実機検証、特に Android の `BluetoothGatt` でビジー／失敗が確認された場合の `discoverServices` 結果共有・GATT 操作直列化キューの導入）
- UI 実装・画面連携（`devices_page.dart` の接続、ボタン無効化 UI、権限設定誘導、手動復旧 UI、画面離脱時のスキャン停止フック）
- スキャン自動停止時の UI 通知（SnackBar 等で「タイムアウトで自動停止した」ことを手動停止と区別して表示したい場合、`BleControllerState` に `lastScanStopReason` のような停止理由フィールドや通知種別を追加する。なお、正常な最大スキャン時間到達とネイティブ API のタイムアウト障害が混ざらないよう、`BleErrorCode` の拡張または `lastScanStopReason` の追加を検討）
- 権限取得中の画面離脱・アプリバックグラウンド遷移
- 登録済みデバイスの永続化・再接続フロー
- iOS / Android / Windows 実機でのタイムアウト値チューニング
