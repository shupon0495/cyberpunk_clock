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
│   │   │   ├── ble_service_provider.dart
│   │   │   ├── ble_timeouts_provider.dart
│   │   │   └── registered_devices_repository_provider.dart
│   │   ├── state/
│   │   │   ├── core/
│   │   │   │   ├── ble_availability_provider.dart
│   │   │   │   └── ble_controller_provider.dart
│   │   │   ├── gatt/
│   │   │   │   ├── ble_battery_level_provider.dart
│   │   │   │   └── ble_device_info_provider.dart
│   │   │   └── registry/
│   │   │       └── registered_devices_provider.dart
│   │   └── derived/
│   │       └── connected_registered_device_provider.dart
│   └── theme/
│       ├── di/
│       │   └── appearance_repository_provider.dart
│       └── state/
│           └── theme_provider.dart
│
├── repositories/
│   ├── ble/
│   │   └── registered_devices_repository.dart
│   └── theme/
│       └── appearance_repository.dart
│
├── services/
│   └── ble_service.dart
│
└── models/
    ├── ble/
    │   ├── ble_availability_state.dart
    │   ├── ble_characteristic_property.dart
    │   ├── ble_connection_event.dart
    │   ├── ble_controller_state.dart
    │   ├── ble_device_info.dart
    │   ├── ble_error_code.dart
    │   ├── ble_exception.dart
    │   ├── ble_gatt_characteristic.dart
    │   ├── ble_gatt_service.dart
    │   ├── ble_native_connection_state.dart
    │   ├── ble_phase.dart
    │   ├── ble_scanned_device.dart
    │   ├── ble_standard_uuids.dart
    │   ├── ble_timeouts.dart
    │   ├── ble_transition.dart
    │   └── registered_device.dart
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