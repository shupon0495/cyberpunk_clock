# KEIKO

KEIKOは、Bluetooth Low Energy（BLE）を使って時計本体の状態を確認し、設定や接続機器を管理するためのFlutterアプリです。

現在は起動処理・ルーティングの基盤、BLE通信基盤（単一状態機械・汎用GATT通信・Battery / Device Information 標準プロファイル）、登録済み機器および外観設定の永続化に加え、主要画面（`/devices`・`/devices/scan`・`/home`・`/settings`）の初期実装まで完了しています。起動すると保存済みの外観設定を読み込み、`/devices` 画面を表示します。

## 実装予定の機能

### 機器管理

- 周辺のBLE機器の検索、接続、切断
- 機器の登録、削除、登録名の変更
- 登録済み機器への再接続

### 時計本体の管理

- 接続状態・バッテリー残量・デバイス情報の確認
- 時計本体の設定の取得・変更

### アプリ設定

- カラーテーマ、フォント、壁紙の変更

## 使用技術

| 技術 | 用途 |
| --- | --- |
| [Flutter](https://flutter.dev/) | アプリケーション開発 |
| [Dart](https://dart.dev/) | 開発言語 |
| [Riverpod](https://riverpod.dev/) | 状態管理 |
| [GoRouter](https://pub.dev/packages/go_router) | 画面遷移・ルーティング |
| [universal_ble](https://pub.dev/packages/universal_ble) | BLE通信 |
| [SharedPreferences](https://pub.dev/packages/shared_preferences) | データの永続化 |
| [Very Good Analysis](https://pub.dev/packages/very_good_analysis) | 静的解析・Lint |

## 開発環境の構築

[pubspec.yaml](pubspec.yaml) のDart SDK要件（`>=3.13.3 <4.0.0`）を満たすFlutter SDKと、対象プラットフォームの開発環境を用意してください。

### リポジトリの取得

```bash
git clone https://github.com/shupon0495/cyberpunk_clock.git
cd cyberpunk_clock
```

### 開発環境の確認と依存パッケージの取得

```bash
flutter doctor
flutter pub get
```

### アプリの起動

実機を接続するか、エミュレーター／シミュレーターを起動してから実行します。開発・BLE動作確認用途として Windows PC 上での直接実行にも対応しています。

```bash
flutter run

# Windows PC で実行する場合
flutter run -d windows
```

## アーキテクチャ

責務ごとにディレクトリを分けるLayer First方式を採用します。

### 目標とするディレクトリ構成

```text
lib/
├── main.dart
├── app.dart
├── router/
├── layouts/
├── pages/
├── widgets/
├── providers/
├── repositories/
├── services/
└── models/
```

| ファイル・ディレクトリ | 責務 |
| --- | --- |
| `main.dart` | アプリの初期化・起動 |
| `app.dart` | アプリ全体の設定 |
| `router/` | 画面遷移・ルート定義 |
| `layouts/` | 共通画面レイアウト |
| `pages/` | 画面単位のUI |
| `widgets/` | 再利用可能なUI部品 |
| `providers/` | 状態管理・状態変更・派生状態 |
| `repositories/` | データの保存・取得 |
| `services/` | BLE通信・外部処理 |
| `models/` | データ構造の定義 |

### 設計方針

- UI、状態管理、外部通信の責務を分離する。
- UIはProviderを通じて状態を参照・変更する。
- 同じ情報を複数の変更可能な状態として保持しない。
- 他の状態から算出できる情報には派生Providerを使う。
- 永続化に伴う読み書きやデータ変換はRepositoryに分離する。
- 各ディレクトリは必要に応じて機能単位で細分化する。

### 想定する依存関係

```mermaid
flowchart TD
    UI[Pages / Layouts / Widgets] --> Providers
    Providers --> Repositories
    Providers --> Services
    Repositories --> SharedPreferences
    Services --> BLE[BLE機器]
```

## 開発コマンド

| 操作 | コマンド |
| --- | --- |
| コード生成 | `dart run build_runner build --delete-conflicting-outputs` |
| コードの整形 | `dart format lib test` |
| 静的解析 | `flutter analyze` |
| テスト | `flutter test` |

## ドキュメント

- [アプリケーション仕様書](docs/application_architecture.md) — 機能要件、使用技術、状態管理、設計方針
- [ディレクトリ構成](docs/directory_architecture.md) — ディレクトリ構成と各層の責務
- [BLE 基盤・Provider 設計](docs/ble_architecture.md) — `universal_ble` 境界変換、BLE モデル・Service・Provider 構成
- [UI 設計・画面仕様書](docs/ui_architecture.md) — 画面構成・階層型ナビゲーション・BLE状態連携方針
