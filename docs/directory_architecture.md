# アプリ内ディレクトリ構成について
```
lib/
├── main.dart
├── app.dart
│
├── router/
│   └── app_router.dart
│
├── layouts/
│
├── pages/
│   ├── home/
│   ├── devices/
│   └── settings/
│
├── widgets/
│
├── providers/
│   ├── theme_provider.dart
│   └── ble/
│       ├── di/
│       ├── state/
│       └── derived/
│
├── repositories/
│
├── services/
│   └── ble_service.dart
│
└── models/
    └── ble/
```

|ディレクトリ|役割|
| --- | --- |
|router | 画面遷移・ルート定義
|pages | 画面単位のUI
|widgets | 再利用可能なUI部品
|providers | 状態管理・状態変更・派生状態
|repositories | データの保存・取得
|services | 外部通信・機器固有の処理
|models | データの構造定義