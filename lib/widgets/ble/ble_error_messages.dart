import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/models/theme/appearance.dart';

String bleErrorMessage(BleException error) {
  return switch (error.code) {
    BleErrorCode.permissionDenied => 'Bluetooth の権限が許可されていません。端末の設定を確認してください。',
    BleErrorCode.bluetoothUnavailable => 'Bluetooth が利用できません。オンにしてから再試行してください。',
    BleErrorCode.connectionTimeout => '機器への接続がタイムアウトしました。距離や電源を確認してください。',
    BleErrorCode.operationTimeout => 'BLE 通信がタイムアウトしました。しばらく待ってから再試行してください。',
    BleErrorCode.connectionFailed => '機器への接続に失敗しました。',
    BleErrorCode.deviceDisconnected => '機器との接続が切断されました。',
    BleErrorCode.scanFailed => '周辺機器のスキャンに失敗しました。',
    BleErrorCode.operationCancelled => '操作がキャンセルされました。',
    BleErrorCode.serviceNotFound => '必要な BLE サービスが機器に見つかりませんでした。',
    BleErrorCode.characteristicNotFound => '必要な BLE 特性が機器に見つかりませんでした。',
    BleErrorCode.notSupported => 'この操作は現在の環境または機器ではサポートされていません。',
    BleErrorCode.readFailed => '機器からのデータ読み取りに失敗しました。',
    BleErrorCode.writeFailed => '機器へのデータ書き込みに失敗しました。',
    BleErrorCode.invalidArgument => '入力または指定された機器情報が不正です。',
    BleErrorCode.unknown => 'BLE 通信で予期しないエラーが発生しました。',
  };
}

String bleRejectionMessage(BleRejectionReason reason) {
  return switch (reason) {
    BleRejectionReason.recoveryRequired => 'BLE の状態復旧が必要です。上部バナーから復旧を実行してください。',
    BleRejectionReason.busy => '別の BLE 処理を実行中です。完了までお待ちください。',
    BleRejectionReason.cannotScanWhileConnected =>
      '機器に接続中はスキャンできません。先に接続を切断してください。',
    BleRejectionReason.alreadyConnectedToAnotherDevice =>
      '別の機器に接続中です。先に切断してから切り替えてください。',
    BleRejectionReason.cannotClearWhileScanning => 'スキャン中は検出リストをクリアできません。',
    BleRejectionReason.invalidDeviceId => '機器 ID が不正です。',
    BleRejectionReason.bluetoothUnavailable => 'Bluetooth が利用できません。',
  };
}

String? bleAvailabilityBannerMessage(BleAvailabilityState state) {
  return switch (state) {
    BleAvailabilityState.poweredOn => null,
    BleAvailabilityState.poweredOff =>
      'Bluetooth がオフになっています。機器と通信するには有効にしてください。',
    BleAvailabilityState.unauthorized => 'Bluetooth の権限がありません。端末の設定から許可してください。',
    BleAvailabilityState.unsupported => 'この端末は Bluetooth Low Energy に対応していません。',
    BleAvailabilityState.resetting => 'Bluetooth をリセットしています。しばらくお待ちください。',
    BleAvailabilityState.unknown => 'Bluetooth の状態を確認しています…',
  };
}

String registeredDeviceErrorMessage(RegisteredDeviceException error) {
  return switch (error.code) {
    RegisteredDeviceErrorCode.invalidDeviceId => '機器 ID が不正です。',
    RegisteredDeviceErrorCode.invalidName => '登録名を入力してください。',
    RegisteredDeviceErrorCode.deviceNotFound => '対象の登録済み機器が見つかりませんでした。',
    RegisteredDeviceErrorCode.persistenceFailed => '機器情報の保存に失敗しました。',
    RegisteredDeviceErrorCode.unknown => '機器情報の更新中にエラーが発生しました。',
  };
}

String appearanceErrorMessage(AppearanceException error) {
  return switch (error.code) {
    AppearanceErrorCode.persistenceFailed => '外観設定の保存に失敗しました。',
    AppearanceErrorCode.unknown => '外観設定の更新中にエラーが発生しました。',
  };
}
