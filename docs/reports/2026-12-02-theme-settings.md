# 外観設定の追加

## 1. 人間に確認してほしいこと

<aside>

実装完了。判断待ちなし。レビュー時は Settings の Accent color を開き、色見本を選んで Apply を押すと配色の変化を確認できます。

</aside>

## 2. 指示に対する達成状況

| 項目 | 実装 | 検証 |
| --- | --- | --- |
| 作業ブランチ | 完了。取得した `origin/main`（`a301ad8`）を起点に `codex/theme-settings` を作成。 | ブランチ名と起点を Git で確認。 |
| テーマ | 完了。端末設定に従う、ライト、ダークを選択できる。 | 端末の明暗設定への追従とダークの適用をテストで確認。 |
| 色 | 完了。9色のパレットからアクセント色を選べる。 | 選択表示、キャンセル、配色への適用、既存のカスタム色の読み込みと選択した色の復元をテストで確認。 |
| フォント | 完了。システム既定、Orbitron、Space Mono から選択できる。 | フォントの適用をテストで確認。 |
| 設定の保存 | 完了。3項目を端末の設定ストアに保存し、起動時に読み込む。 | アプリを作り直し、全項目の復元をテストで確認。 |

<details>
<summary>検証コマンド</summary>

- `dart format --output=none --set-exit-if-changed .` 成功
- `flutter analyze --no-pub --fatal-infos --fatal-warnings` 指摘なし
- `flutter test --no-pub` 3件成功
- `flutter build web --no-pub --no-web-resources-cdn` 成功
- 初回実装では Chromium の幅390ピクセルの画面で、ダーク、アクセント色、Orbitron の再読み込み後の復元を確認
- 2026-12-03 のパレット変更後は Chromium の幅390ピクセルの画面で、Cyan の選択、キャンセル、適用と再読み込み後の復元を確認
- ネイティブアプリの実機操作は未確認

</details>

## 3. 選んだ実装方法と変更箇所

- 既存の Settings ルートに操作画面を追加。テーマとフォントはドロップダウンから、アクセント色は色見本と名前を並べたパレットから選ぶ。以前保存したパレット外の色は Custom color として表示する。 [AppearancePage](../../lib/settings/appearance_page.dart)・[createRouter](../../lib/routing/router.dart)
- アクセント色からライト用とダーク用の Material 配色を生成し、アプリ全体に適用する。初期値には端末のテーマ設定と従来の紫を採用した。 [Appearance](../../lib/settings/appearance.dart)・[MyApp](../../lib/main.dart)
- 設定を1組として SharedPreferences に保存する。連続変更時は操作順に書き込み、保存に失敗した場合は画面に表示する。 [MyApp](../../lib/main.dart)
- オフラインで使えるよう、選択可能な2書体とライセンスを同梱した。 [pubspec.yaml](../../pubspec.yaml)・[Orbitron ライセンス](../../assets/fonts/Orbitron-OFL.txt)・[Space Mono ライセンス](../../assets/fonts/SpaceMono-OFL.txt)
- 既存のタブ切り替えに加え、外観設定の反映と復元をウィジェットテストで検証する。 [ウィジェットテスト](../../test/widget_test.dart)

## 4. うまくいかなかったことと次の手段

Cloud 環境のブラウザーでは Flutter の描画用 CDN への接続に失敗した。この環境で Web 版を確認する場合は、描画用ファイルを同梱する `--no-web-resources-cdn` を指定する。
