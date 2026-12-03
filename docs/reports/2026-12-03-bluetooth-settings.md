# Settings から BLE 接続を開く

## 1. 人間に確認してほしいこと

<aside>

実装完了。判断待ちなし。対応端末では **Settings → Bluetooth connection** を開き、XIAO BLE を搭載した時計で機器の検出、接続、PING の受信、切断を確認できる。

</aside>

## 2. 指示に対する達成状況

| 項目 | 状態 | 検証 |
| --- | --- | --- |
| BLE 接続設定を表示 | 完了。Settings に入口を追加し、戻るボタンで外観設定へ戻れる。 | Android・Linux・Windows を想定したウィジェットテストで確認。 |
| 既存の BLE デモを統合 | 完了。機器の検出、接続、応答付きの PING 送信、切断を利用できる。 | 模擬機器で検出、接続、送信データ、書き込み応答、切断を確認。Android の権限拒否と再試行も検証。 |
| XIAO BLE 実機検証 | 未確認。 | 検証用の実機と Bluetooth アダプターがないため、実機での検出、接続、送受信、切断は未確認。 |

<details>
<summary>検証コマンド</summary>

- Flutter 3.50.1 で `flutter pub get` 成功
- `dart format --output=none --set-exit-if-changed .` 成功
- `flutter analyze --no-pub --fatal-infos --fatal-warnings` 指摘なし
- `flutter test --no-pub` 6件成功

</details>

## 3. 選んだ実装方法と変更箇所

- 外観設定から Bluetooth connection を開く子ルートを追加し、接続画面でも Settings タブが選択状態になるようにした。 [外観設定](../../lib/settings/appearance_page.dart) · [ルーター](../../lib/routing/router.dart)
- 旧ブランチの Universal BLE を使った接続デモと Android 権限処理を再利用した。デモはサービス `259d5ef0-65d6-40b3-8973-6706abb961de` のキャラクタリスティック `259d5ef1-65d6-40b3-8973-6706abb961de` に UTF-8 の `PING` を応答付きで書き込む。 [BLE 接続画面](../../lib/ble_demo_page.dart) · [Android 権限処理](../../android/app/src/main/kotlin/com/example/cyberpunk_clock/MainActivity.kt) · [旧 PR #6](https://github.com/shupon0495/cyberpunk_clock/pull/6)
- 対応する3プラットフォームについて、Settings からの遷移と模擬機器での通信をテストした。 [BLE テスト](../../test/ble_demo_test.dart)

## 4. うまくいかなかったことと次の手段

作業環境には検証用の XIAO BLE 実機と Bluetooth アダプターがない。実機検証時はデモ用のサービスと書き込み先を公開した時計を使用し、アプリで GATT の書き込み応答、時計側で `PING` の受信を確認する。
