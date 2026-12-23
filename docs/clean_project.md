# KEIKO の実装に向けた整理案

基準は main の `bc25180`、[アプリ仕様書](application_architecture.md) と [ディレクトリ構成](directory_architecture.md)。以下は移行案であり、仕様書の未決事項は保留する。

初回の目標は、登録済み機器一覧から起動し、実機がなくても画面遷移と外観設定を検証できる状態。既存のテーマ・フォント・保存済み設定を維持し、デモ固有の操作を製品の仕様から切り離す。

## 変更順と完了条件

### 1. 起動処理と外観設定を分離する

- `lib/main.dart` には初期化と `ProviderScope` を使った起動を残す。`lib/app.dart` に `MaterialApp.router` を移し、外観変更時もルーターを再生成しない。
- `lib/settings/appearance.dart` から値と入力検証を `models/appearance.dart`、読み書きを `repositories/appearance_repository.dart` に移す。既存キー `appearance` の「モード,色,フォント」を読み込めるようにする。壁紙追加時にも旧データを復元できるようにする。
- `providers/theme_provider.dart` の AsyncNotifier に更新を集約し、`ValueNotifier` と画面への更新コールバックを削る。連続保存の順序保証と失敗通知は維持する。
- `lib/settings/appearance_page.dart` は `pages/settings/` に移し、Provider 経由で読み書きする。フォントとライセンス資産は残す。
- **確認**　旧データの復元、不正値の既定値への切り替え、連続変更後の再起動、システムテーマ追従、保存失敗後の再試行をテストする。

### 2. 仮のタブを機器管理の導線に置き換える

`lib/routing/router.dart` を `lib/router/app_router.dart` に移す。Clock・Alarm・Timer の仮表示と4タブ固定の選択処理を削る。共通の枠が必要なら `layouts/` に置く。以下のパスは提案。

| パス | 画面と遷移 |
| --- | --- |
| `/` | 登録済み一覧。未登録なら検索への案内を表示 |
| `/devices/search` | BLE検索。登録後は一覧へ戻る |
| `/devices/:id/customize` | 一覧で選んだ時計の設定。未知のIDなら一覧へ戻れる案内を表示 |
| `/settings` | 外観設定。ライセンス画面への入口を追加 |
| `/settings/licenses` | ライセンス表示 |

**確認**　`test/widget_test.dart` の4タブ前提を上記の遷移と戻る操作に差し替える。外観変更後も現在の画面を維持する。旧 `/settings/bluetooth` は検索画面への移行と同時に入口を更新する。

### 3. 機器登録とBLE通信を分ける

- `models/registered_device.dart` にIDと登録名を定義する。登録・改名・削除は一覧の AsyncNotifier に集約し、Repository で SharedPreferences に JSON 文字列として保存する。
- `lib/ble_demo_page.dart` の権限確認、検索・停止、接続・切断、購読解除、タイムアウト処理を `services/` 配下の BLE サービスに移す。画面には表示と操作だけを残す。検索終了時はスキャンを止め、画面破棄と機器の切断を分ける。
- `providers/ble/` で検索結果と接続状態を個別に管理する。接続先の登録情報は接続IDと一覧から導出する。検索結果・接続状態は保存しない。
- 検索・接続の代替が動いた段階でデモ画面、固定UUID、PING送信と専用メッセージを削る。`test/ble_demo_test.dart` はサービスの偽物で検索停止・接続失敗・切断を検証するテストへ置き換える。
- **確認**　実機なしで登録・改名・削除と再起動後の復元を検証する。接続中の改名が派生状態に反映され、再起動後に接続済みと誤表示しないことを確認する。

## 仕様確定まで保留する変更

- 仕様は FlutterReactiveBle、現行は `universal_ble` でデモ対象は Android・Linux・Windows。先に対象OSとライブラリの対応範囲を照合する。移行先で動作確認してから `pubspec.yaml`、ロックファイル、Android の Manifest と MainActivity の権限処理を整理する。各OSのプロジェクトは残す。
- 機器IDの安定性と再接続条件が決まるまで、自動再接続の挙動は固定しない。バッテリー取得と時計設定の読み書きは通信仕様と設定項目の確定後に実装する。
- 壁紙の選択元・保存方法や画面の詳細は別途決める。未実装の操作を成功扱いにしない。

各段階で `flutter analyze` と `flutter test` を実行する。通信部分は対象OSの実機でも検証する。移行に合わせて README の初期テンプレート、旧デモ手順、存在しない接続レポートへのリンクを起動・検証手順と仕様書へのリンクに更新する。
