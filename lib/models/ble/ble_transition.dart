import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:flutter/foundation.dart';

enum BleUserAction {
  startScan,
  stopScan,
  connect,
  disconnect,
  recover,
  clearScannedDevices,
}

enum BleActionDecisionKind { allowed, noOp, rejected }

enum BleRejectionReason {
  recoveryRequired,
  busy,
  cannotScanWhileConnected,
  alreadyConnectedToAnotherDevice,
  cannotClearWhileScanning,
  invalidDeviceId,
  bluetoothUnavailable,
}

@immutable
/// 遷移の判定結果の入れ物を用意する
class BleActionDecision {
  const new _({required this.kind, this.nextPhase, this.rejectionReason});

  const new allowed(BlePhase nextPhase)
    : this._(kind: BleActionDecisionKind.allowed, nextPhase: nextPhase);

  const new noOp() : this._(kind: BleActionDecisionKind.noOp);

  const new rejected(BleRejectionReason reason)
    : this._(kind: BleActionDecisionKind.rejected, rejectionReason: reason);

  final BleActionDecisionKind kind;
  final BlePhase? nextPhase;
  final BleRejectionReason? rejectionReason;

  bool get isAllowed => kind == BleActionDecisionKind.allowed;

  bool get isNoOp => kind == BleActionDecisionKind.noOp;

  bool get isRejected => kind == BleActionDecisionKind.rejected;

  @override
  String toString() => switch (kind) {
    BleActionDecisionKind.allowed =>
      'BleActionDecision.allowed(${nextPhase?.name})',
    BleActionDecisionKind.noOp => 'BleActionDecision.noOp()',
    BleActionDecisionKind.rejected =>
      'BleActionDecision.rejected(${rejectionReason?.name})',
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BleActionDecision &&
        other.kind == kind &&
        other.nextPhase == nextPhase &&
        other.rejectionReason == rejectionReason;
  }

  @override
  int get hashCode => Object.hash(kind, nextPhase, rejectionReason);
}

/// 実際にBLE状態遷移の可否を決めるルールに沿って遷移の判定結果を作る
BleActionDecision evaluateBleTransition({
  required BleControllerState state,
  required BleUserAction action,
  String? deviceId,
  BleAvailabilityState? availability,
}) {
  final normalizedTarget = deviceId?.trim().toLowerCase();
  final normalizedCurrent = state.deviceId?.trim().toLowerCase();

  // Priority 1: 遷移表チェック
  final decision = switch (state.phase) {
    // 現在の状態ごとに分岐する
    // 1ループ目が現在の状態(行)に相当し、内部が求める操作(列)に相当する

    // recoveryは特殊で、現在の状態をproviderで確認してからいずれかの状態に移行する
    BlePhase.recoveryRequired => switch (action) {
      BleUserAction.recover => const BleActionDecision.allowed(
        BlePhase.recoveryRequired,
      ),
      BleUserAction.startScan ||
      BleUserAction.stopScan ||
      BleUserAction.connect ||
      BleUserAction.disconnect ||
      BleUserAction.clearScannedDevices => const BleActionDecision.rejected(
        BleRejectionReason.recoveryRequired,
      ),
    },
    BlePhase.startingScan ||
    BlePhase.stoppingScan ||
    BlePhase.connecting ||
    BlePhase.disconnecting => const BleActionDecision.rejected(
      BleRejectionReason.busy,
    ),
    BlePhase.idle => switch (action) {
      BleUserAction.startScan => const BleActionDecision.allowed(
        BlePhase.startingScan,
      ),
      BleUserAction.stopScan ||
      BleUserAction.disconnect ||
      BleUserAction.recover => const BleActionDecision.noOp(),
      BleUserAction.connect => const BleActionDecision.allowed(
        BlePhase.connecting,
      ),
      BleUserAction.clearScannedDevices => const BleActionDecision.allowed(
        BlePhase.idle,
      ),
    },
    BlePhase.scanning => switch (action) {
      BleUserAction.startScan ||
      BleUserAction.disconnect ||
      BleUserAction.recover => const BleActionDecision.noOp(),
      BleUserAction.stopScan => const BleActionDecision.allowed(
        BlePhase.stoppingScan,
      ),
      BleUserAction.connect => const BleActionDecision.allowed(
        BlePhase.connecting,
      ),
      BleUserAction.clearScannedDevices => const BleActionDecision.rejected(
        BleRejectionReason.cannotClearWhileScanning,
      ),
    },
    BlePhase.connected => switch (action) {
      BleUserAction.startScan => const BleActionDecision.rejected(
        BleRejectionReason.cannotScanWhileConnected,
      ),
      BleUserAction.stopScan ||
      BleUserAction.recover => const BleActionDecision.noOp(),
      BleUserAction.disconnect => const BleActionDecision.allowed(
        BlePhase.disconnecting,
      ),
      BleUserAction.clearScannedDevices => const BleActionDecision.allowed(
        BlePhase.connected,
      ),
      BleUserAction.connect =>
        (normalizedTarget == null || normalizedTarget.isEmpty)
            ? const BleActionDecision.rejected(
                BleRejectionReason.invalidDeviceId,
              )
            : (normalizedTarget == normalizedCurrent
                  ? const BleActionDecision.noOp()
                  : const BleActionDecision.rejected(
                      BleRejectionReason.alreadyConnectedToAnotherDevice,
                    )),
    },
  };

  if (!decision.isAllowed) {
    return decision;
  }

  // Priority 2: 有効なデバイスIDかのチェック
  if (action == BleUserAction.connect &&
      (normalizedTarget == null || normalizedTarget.isEmpty)) {
    return const BleActionDecision.rejected(BleRejectionReason.invalidDeviceId);
  }

  // Priority 3: Bluetooth機能の有効状態チェック
  if ((action == BleUserAction.startScan || action == BleUserAction.connect) &&
      availability != null &&
      availability != BleAvailabilityState.poweredOn) {
    return const BleActionDecision.rejected(
      BleRejectionReason.bluetoothUnavailable,
    );
  }

  return decision;
}
