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
│   ├── di/
│   │   └── shared_preferences_provider.dart
│   ├── ble/
│   │   ├── di/
│   │   ├── state/
│   │   └── derived/
│   └── theme/
│       ├── di/
│       │   └── appearance_repository_provider.dart
│       └── state/
│           └── theme_provider.dart
│
├── repositories/
│   └── theme/
│       └── appearance_repository.dart
│
├── services/
│   └── ble_service.dart
│
└── models/
    ├── ble/
    └── theme/
        └── appearance.dart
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