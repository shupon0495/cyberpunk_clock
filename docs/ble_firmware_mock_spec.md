# XIAO nRF52840 Plus BLE モックファームウェア仕様書

Flutter アプリ（`cyberpunk_clock`）の BLE 実機テストを行うための、Zephyr RTOS (`west`) ベース・モックファームウェアの実装仕様書です。  
別リポジトリでファームウェアを実装する際の参照仕様として使用します。

アプリ側の BLE 設計・実装詳細は [ble_architecture.md](ble_architecture.md) を参照してください。

---

## 1. 目的とスコープ

現在の `cyberpunk_clock` アプリに実装済みの以下機能を実機で一通り検証できる、最小構成の BLE Peripheral モックを作成する。

1. **GAP 基本機能**: スキャン検出（アドバタイズ）、接続、切断、切断後の自動再アドバタイズ
2. **Battery Service (`0x180F`)**: `Read`（初回値取得）および `Notify`（定期更新・購読/解除）
3. **Device Information Service (`0x180A`)**: 標準 6 項目の UTF-8 文字列 `Read`

※ 時計固有のカスタム GATT Service / Characteristic は仕様未確定のため、本モックの初回スコープ外とする（将来 `BT_GATT_SERVICE_DEFINE` で追加しやすい構成にする）。

---

## 2. 対象ハードウェア・開発環境

| 項目 | 仕様 |
| --- | --- |
| 対象ボード | **Seeed Studio XIAO nRF52840 Plus** |
| ビルドシステム | Zephyr RTOS / nRF Connect SDK (`west`) |
| ボードターゲット | 第 1 候補: `xiao_nrf52840_plus`<br>フォールバック: `xiao_ble` または `xiao_ble/nrf52840`（※利用中の Zephyr / NCS バージョンに `xiao_nrf52840_plus` が未収録の場合。本モックは底面追加 9 パッドを使わないため電気的に互換動作する） |
| リポジトリ形態 | **Freestanding Zephyr Application**（アプリ単体リポジトリ：`CMakeLists.txt`, `prj.conf`, `src/main.c`, `README.md` の軽量構成とし、Zephyr / NCS 本体は既存環境を参照） |
| 書き込み方式 | UF2 ブートローダ（`CONFIG_BUILD_OUTPUT_UF2=y` により生成される `build/zephyr/zephyr.uf2` を、リセットボタン 2 回押しでマウントされる USB ドライブへコピー） |

---

## 3. GAP（アドバタイズ・接続・切断）仕様

### 3.1 デバイス名・アドバタイズパケット
- **デバイス名** (`CONFIG_BT_DEVICE_NAME`): `CyberpunkClock-Mock`
- **接続モード**: Connectable / General Discoverable（ペアリング・ボンディング不要、認証なしオープン接続）
- **Advertising Data (`ad`)**:
  - Flags: `BT_LE_AD_GENERAL | BT_LE_AD_NO_BREDR`
  - 16-bit Service UUIDs (`BT_DATA_UUID16_ALL`):
    - `0x180F`（Battery Service）
    - `0x180A`（Device Information Service）
- **Scan Response Data (`sd`)**:
  - Complete Local Name (`BT_DATA_NAME_COMPLETE`): `CONFIG_BT_DEVICE_NAME`  
  （※31 バイトのアドバタイズ上限に収めるため、デバイス名は Scan Response 側へ配置する）

### 3.2 接続・切断・再アドバタイズ
- 同時接続数: 1 台（`CONFIG_BT_MAX_CONN=1`）
- **切断時の自動再アドバタイズ（必須）**:
  - アプリ側から切断された場合やリンクロストした場合に、自動でアドバタイズを再開すること。
  - `disconnected` コールバック内で直接 `bt_le_adv_start()` を呼ぶと環境によって失敗・デッドロックするケースがあるため、**`k_work`（システムワークキュー）へオフロードして再アドバタイズを開始**すること。
- **ペアリング / セキュリティ**:
  - 現時点のアプリ側は暗号化・ペアリングを前提としていないため、すべての Characteristic は Security Level 1（認証・暗号化不要）で Read / Notify 可能とする。

### 3.3 タイムアウトとの整合（参考）
アプリ側（`BleTimeouts`）のタイムアウト初期仮値は以下のとおり。モック側はこれらに対して十分高速に応答すること。
- `connect`: 10s
- `disconnect`: 5s
- `discoverServices`: 10s
- `gattOperation` (Read / Write / Subscribe / Unsubscribe): 5s

---

## 4. GATT サービス・キャラクタリスティック仕様

アプリ側は `BleStandardUuids` で 16-bit / 128-bit UUID を正規化して一致判定する。Bluetooth SIG 標準の 16-bit UUID をそのまま使用すればよい。

### 4.1 Battery Service (`0x180F`)

Zephyr 標準サブシステム **`CONFIG_BT_BAS=y`** を使用する。

| 項目 | 仕様 |
| --- | --- |
| Service UUID | `0x180F` (`BT_UUID_BAS`) |
| Characteristic UUID | `0x2A19` (`BT_UUID_BAS_BATTERY_LEVEL`) |
| Properties | `Read`, `Notify`（CCCD 有効） |
| Payload 形式 | 1 byte (`uint8_t`), 有効範囲 `0..100`（アプリ側デコーダ `decodeBleBatteryLevel` は空配列または `> 100` を `null` 扱い） |
| モック動作 | 初期値 `100`%。起動後から一定周期（**5 秒ごと**）で `bt_bas_set_battery_level(level)` を呼び出し、`100 → 95 → 90 → ... → 0 → 100` のように 5% 刻みで循環更新する |

#### アプリ側の挙動（検証ポイント）
- 接続時に `discoverServices` → `readCharacteristic` で初回値を取得し、続けて `subscribeNotifications` で CCCD を有効化する。
- 5 秒ごとに値が変化することで、初回 Read と Notify のリアルタイム更新の両方を実機検証できる。
- UI 離脱時・破棄時には `unsubscribeCharacteristic` が呼ばれるため、CCCD 解除後に再購読しても破綻しないこと（`CONFIG_BT_BAS=y` の標準実装で自動対応される）。

### 4.2 Device Information Service (`0x180A`)

Zephyr 標準サブシステム **`CONFIG_BT_DIS=y`** を使用し、Kconfig（`prj.conf`）で全 6 項目を静的に設定する（C コードの記述不要）。

| Characteristic | UUID | Properties | Zephyr Kconfig | モック設定値（例） |
| --- | --- | --- | --- | --- |
| Manufacturer Name String | `0x2A29` | `Read` | `CONFIG_BT_DIS_MANUF` | `"CyberpunkClock Lab"` |
| Model Number String | `0x2A24` | `Read` | `CONFIG_BT_DIS_MODEL` | `"XIAO-NRF52840-PLUS-MOCK"` |
| Serial Number String | `0x2A25` | `Read` | `CONFIG_BT_DIS_SERIAL_NUMBER=y`<br>`CONFIG_BT_DIS_SERIAL_NUMBER_STR` | `"MOCK-0001"` |
| Hardware Revision String | `0x2A27` | `Read` | `CONFIG_BT_DIS_HW_REV=y`<br>`CONFIG_BT_DIS_HW_REV_STR` | `"rev1.0"` |
| Firmware Revision String | `0x2A26` | `Read` | `CONFIG_BT_DIS_FW_REV=y`<br>`CONFIG_BT_DIS_FW_REV_STR` | `"0.1.0-mock"` |
| Software Revision String | `0x2A28` | `Read` | `CONFIG_BT_DIS_SW_REV=y`<br>`CONFIG_BT_DIS_SW_REV_STR` | `"zephyr-mock"` |

#### アプリ側の挙動（検証ポイント）
- `bleDeviceInfoProvider` は `discoverServices` で `0x180A` を検出後、上記 6 項目を順次 `readCharacteristic` し、UTF-8 デコード（末尾の `\x00` と空白を除去）して `BleDeviceInfo` を構築する。
- 全 6 項目が正しく読み出せること。

---

## 5. 実装上の注意点（Zephyr / NCS バージョン差）

WSL 環境に入っている Zephyr / nRF Connect SDK のバージョンに応じて、以下を確認・適合させること。

1. **ボードターゲット名の確認**  
   ビルド前に `west boards | grep -i xiao` を実行し、`xiao_nrf52840_plus` が利用可能か確認する。未収録の場合は `xiao_ble/nrf52840` または `xiao_ble` を使用する。
2. **アドバタイズオプションのマクロ名**  
   - Zephyr 4.x / NCS v2.9+ では `BT_LE_ADV_OPT_CONNECTABLE` が廃止され `BT_LE_ADV_OPT_CONN` に変更されている。
   - `BT_LE_ADV_CONN_FAST_2` 等の定義済みパラメータマクロ、または環境にあるヘッダ（`zephyr/bluetooth/bluetooth.h`）に合わせてコンパイルが通るマクロを使用する。
3. **UF2 出力の確認**  
   `prj.conf` に `CONFIG_BUILD_OUTPUT_UF2=y` を明記する（ボードデフォルトで有効な場合もあるが明示しておくと確実）。
4. **ログ出力・LED（任意）**  
   - デバッグしやすさのため、接続/切断・バッテリー値更新を `printk` または `LOG_INF` で出力してよい。ただし USB CDC ACM の設定でビルドや起動が不安定になる場合は最小構成（BLE + BAS + DIS のみ）を優先する。
   - オンボード LED（`led0` 等）による状態表示（アドバタイズ中点滅・接続中点灯）は任意。

---

## 6. 推奨ディレクトリ構成（別リポジトリ）

```text
<mock-fw-repo>/
├── CMakeLists.txt
├── prj.conf
├── src/
│   └── main.c
└── README.md   # ビルドコマンド・UF2書き込み手順を記載
```

---

## 7. 完了条件（受け入れチェックリスト）

- [ ] `west build -b <board> ...` がエラーなく成功し、`build/zephyr/zephyr.uf2` が生成される
- [ ] XIAO nRF52840 Plus へ UF2 書き込み後、`CyberpunkClock-Mock` として BLE スキャンで検出できる
- [ ] 接続後、GATT サービス `0x180F`（`0x2A19`）と `0x180A`（`0x2A29`, `0x2A24`, `0x2A25`, `0x2A27`, `0x2A26`, `0x2A28`）がすべて発見できる
- [ ] `0x2A19` の Read で `0..100` の 1 byte 値が取得でき、Notify 購読中に 5 秒間隔で値が更新される
- [ ] `0x180A` の 6 つの Characteristic がすべて期待どおりの UTF-8 文字列として Read できる
- [ ] アプリから切断した直後に自動でアドバタイズが再開され、再度スキャン・再接続できる
