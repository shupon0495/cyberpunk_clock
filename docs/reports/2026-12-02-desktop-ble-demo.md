# Linux・Windows 向け BLE デモ

## 1. 人間に確認してほしいこと

Linux・Windows の Settings に Android スマホ向けの BLE 接続デモを追加した。判断待ちなし。次は BLE アダプターを搭載した各 OS の PC と Android スマホで接続を確認する。

### 実機で接続する

1. PC の Bluetooth をオンにする。Linux ではシステム D-Bus と BlueZ を起動する。Windows でソースからビルドする場合は、Visual Studio の「C++ によるデスクトップ開発」と Windows SDK を用意する。
2. Android スマホの **nRF Connect for Mobile → Advertiser** で広告を作り、**Connectable** をオンにして開始する。スキャン結果で見分けられるよう、設定できる端末では広告またはスキャン応答に端末名を含める。
3. PC で `flutter pub get` 後、`flutter run -d linux` または `flutter run -d windows` で起動する。**Settings → Scan for BLE devices** でスキャンし、スマホを選ぶ。画面が `Connected` になれば GATT 接続が成立している。**Disconnect** で切断する。

[Android 側の設定手順](https://github.com/nordicsemi/Android-nRF-Connect/blob/main/documentation/README.md) · [Universal BLE の OS 別要件](https://pub.dev/packages/universal_ble/versions/3.4.2)

### 固定データの書き込みも試す

Android の nRF Connect の **GATT Server** に次の設定を追加してから接続する。広告にサービス UUID を載せる設定は任意。

| 項目 | 設定 |
|---|---|
| プライマリサービス UUID | `259d5ef0-65d6-40b3-8973-6706abb961de` |
| キャラクタリスティック UUID | `259d5ef1-65d6-40b3-8973-6706abb961de` |
| プロパティと権限 | Write（応答付き）、暗号化を要求しない書き込み権限 |

PC 側で **Send PING** を押し、GATT の書き込み応答を確認する。Android のログで UTF-8 の `PING`（`50 49 4E 47`）を確認する。デモ用 GATT 項目のない機器でも、接続可能な広告を出していれば接続だけを試せる。

## 2. 指示に対する達成状況

| タスク | 状態 | 確認したこと |
|---|---|---|
| Linux のビルド・起動 | 完了 | デバッグビルドを起動し、Settings のスキャン操作まで確認した |
| Windows 向け実装 | 実装完了 | WinRT プラグインの登録と Windows 設定でのウィジェットテストを確認した。Windows でのコンパイルと起動は未確認 |
| BLE の自動テスト | 完了 | Linux・Windows 設定の両方で、模擬 Android 機器を検出し、接続、応答付き書き込み、切断まで通過した。既存のタブ遷移と Android の権限拒否テストも通過した |
| Android スマホ・XIAO BLE 実機 | 未確認 | この環境では Bluetooth アダプターと検証用のスマホ・時計を利用できない。無線での検出、接続、送信・受信、切断は未確認 |

## 3. 選んだ実装方法と変更箇所

- [BleDemoPage](../../lib/ble_demo_page.dart) は、Android・Linux・Windows で Universal BLE を使う。ネイティブのスキャン停止を確認してから対象 ID に接続する。送信先は従来のデモ UUID を使う。
- [依存関係](../../pubspec.yaml) を BSD-3-Clause の Universal BLE 3.4.2 に切り替えた。Linux は Dart から BlueZ、Windows は登録済みの WinRT プラグインを使用する。[Universal BLE ライセンス](https://pub.dev/packages/universal_ble/versions/3.4.2/license)
- [デスクトップ向けテスト](../../test/desktop_ble_demo_test.dart) は、両方のプラットフォーム設定でボタン操作と GATT 書き込みの内容を確認する。

## 4. うまくいかなかったことと次の手段

Linux ネイティブ版は、一時ディレクトリの CMake・Clang・GTK 開発パッケージでビルドした。起動時は不足していた GLES ランタイムを追加して起動を確認した。Settings のスキャン操作ではシステム D-Bus ソケットが存在しないため BlueZ に接続できなかった。Windows ビルドには Windows ホストが必要。各 OS の BLE 対応実機で上記手順を実行すると、無線通信を確認できる。
