import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_controller_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_connection_badge.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_error_messages.dart';
import 'package:cyberpunk_clock/widgets/common/confirm_dialog.dart';
import 'package:cyberpunk_clock/widgets/common/responsive_content.dart';
import 'package:cyberpunk_clock/widgets/common/text_input_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class DevicesPage extends ConsumerWidget {
  const new({super.key});

  String _homeLocation(String deviceId) {
    return Uri(
      path: '/home',
      queryParameters: {'deviceId': deviceId},
    ).toString();
  }

  BleBadgeStatus _badgeStatusFor(
    RegisteredDevice device,
    BleControllerState bleState,
  ) {
    final currentId = bleState.deviceId == null
        ? null
        : RegisteredDevice.normalizeDeviceId(bleState.deviceId!);
    if (currentId != device.deviceId) {
      return BleBadgeStatus.disconnected;
    }
    return switch (bleState.phase) {
      BlePhase.connected => BleBadgeStatus.connected,
      BlePhase.connecting => BleBadgeStatus.connecting,
      BlePhase.disconnecting => BleBadgeStatus.disconnecting,
      _ => BleBadgeStatus.disconnected,
    };
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _disconnectOrNotify(
    BuildContext context,
    WidgetRef ref, {
    String fallbackMessage = '切断が完了しませんでした。',
  }) async {
    final decision = await ref
        .read(bleControllerProvider.notifier)
        .disconnect();
    if (!context.mounted) return false;
    if (decision.isRejected && decision.rejectionReason != null) {
      _showSnackBar(context, bleRejectionMessage(decision.rejectionReason!));
      return false;
    }
    final afterState = ref.read(bleControllerProvider);
    if (afterState.phase != BlePhase.idle) {
      final error = afterState.error;
      _showSnackBar(
        context,
        error != null ? bleErrorMessage(error) : fallbackMessage,
      );
      return false;
    }
    return true;
  }

  Future<void> _onAddDevicePressed(BuildContext context, WidgetRef ref) async {
    final bleState = ref.read(bleControllerProvider);
    if (bleState.needsRecovery) {
      _showSnackBar(context, 'BLE の状態復旧が必要です。上部バナーから復旧を実行してください。');
      return;
    }
    if (bleState.isBusy) {
      _showSnackBar(context, '別の BLE 処理を実行中です。完了までお待ちください。');
      return;
    }
    if (bleState.isConnected) {
      final confirmed = await showConfirmDialog(
        context,
        title: '接続を切断して検索しますか？',
        message: '新しい機器を検索するには、現在接続中の機器を切断する必要があります。',
        confirmLabel: '切断して検索',
      );
      if (!confirmed || !context.mounted) return;
      final disconnected = await _disconnectOrNotify(context, ref);
      if (!disconnected || !context.mounted) return;
    }
    if (context.mounted) {
      unawaited(context.push('/devices/scan'));
    }
  }

  Future<void> _onDeviceTapped(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final bleState = ref.read(bleControllerProvider);
    final currentId = bleState.deviceId == null
        ? null
        : RegisteredDevice.normalizeDeviceId(bleState.deviceId!);

    if (bleState.needsRecovery) {
      _showSnackBar(context, 'BLE の状態復旧が必要です。上部バナーから復旧を実行してください。');
      return;
    }

    if (currentId == device.deviceId &&
        (bleState.phase == BlePhase.connected ||
            bleState.phase == BlePhase.connecting)) {
      unawaited(context.push(_homeLocation(device.deviceId)));
      return;
    }

    if (bleState.isBusy) {
      _showSnackBar(context, '別の BLE 処理を実行中です。完了までお待ちください。');
      return;
    }

    if (bleState.isConnected && currentId != device.deviceId) {
      final confirmed = await showConfirmDialog(
        context,
        title: '接続先を切り替えますか？',
        message: '現在接続中の機器を切断して「${device.name}」に接続します。',
        confirmLabel: '切り替える',
      );
      if (!confirmed || !context.mounted) return;
      final disconnected = await _disconnectOrNotify(
        context,
        ref,
        fallbackMessage: '現在の機器の切断に失敗しました。',
      );
      if (!disconnected || !context.mounted) return;
    }

    final latestBleState = ref.read(bleControllerProvider);
    final availability = ref.read(bleAvailabilityProvider).asData?.value;
    final decision = evaluateBleTransition(
      state: latestBleState,
      action: BleUserAction.connect,
      deviceId: device.deviceId,
      availability: availability,
    );
    if (decision.isRejected && decision.rejectionReason != null) {
      _showSnackBar(context, bleRejectionMessage(decision.rejectionReason!));
      return;
    }

    unawaited(
      ref.read(bleControllerProvider.notifier).connect(device.deviceId),
    );
    if (context.mounted) {
      unawaited(context.push(_homeLocation(device.deviceId)));
    }
  }

  Future<void> _onRenameDevice(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final newName = await showTextInputDialog(
      context,
      title: '登録名を変更',
      labelText: '機器名',
      initialValue: device.name,
    );

    if (newName == null || !context.mounted) return;
    final result = await ref
        .read(registeredDevicesControllerProvider.notifier)
        .rename(device.deviceId, newName);
    if (!context.mounted) return;
    if (!result.isSuccess && result.error != null) {
      _showSnackBar(context, registeredDeviceErrorMessage(result.error!));
    }
  }

  Future<void> _onDisconnectDevice(BuildContext context, WidgetRef ref) async {
    await _disconnectOrNotify(context, ref);
  }

  Future<void> _onRemoveDevice(
    BuildContext context,
    WidgetRef ref,
    RegisteredDevice device,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '登録を解除しますか？',
      message: '「${device.name}」を登録済みリストから削除します。',
      confirmLabel: '削除',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final bleState = ref.read(bleControllerProvider);
    final currentId = bleState.deviceId == null
        ? null
        : RegisteredDevice.normalizeDeviceId(bleState.deviceId!);
    if (currentId == device.deviceId) {
      if (bleState.needsRecovery) {
        _showSnackBar(context, 'BLE の状態復旧が必要です。上部バナーから復旧を実行してください。');
        return;
      }
      if (bleState.isBusy) {
        _showSnackBar(context, '別の BLE 処理を実行中です。完了までお待ちください。');
        return;
      }
      if (bleState.isConnected) {
        final disconnected = await _disconnectOrNotify(
          context,
          ref,
          fallbackMessage: '切断に失敗したため、登録を解除できませんでした。',
        );
        if (!disconnected || !context.mounted) return;
      }
    }

    final result = await ref
        .read(registeredDevicesControllerProvider.notifier)
        .remove(device.deviceId);
    if (!context.mounted) return;
    if (!result.isSuccess && result.error != null) {
      _showSnackBar(context, registeredDeviceErrorMessage(result.error!));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registeredAsync = ref.watch(registeredDevicesControllerProvider);
    final bleState = ref.watch(bleControllerProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _onAddDevicePressed(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('機器を追加'),
      ),
      body: registeredAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ResponsiveContent(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                const SizedBox(height: 12),
                const Text('登録済み機器の読み込みに失敗しました。'),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: () =>
                      ref.invalidate(registeredDevicesControllerProvider),
                  child: const Text('再読み込み'),
                ),
              ],
            ),
          ),
        ),
        data: (devices) {
          if (devices.isEmpty) {
            return ResponsiveContent(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.watch_outlined,
                      size: 64,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '登録済みの機器がありません',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '周辺の BLE 機器を検索して時計を登録しましょう。',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () => _onAddDevicePressed(context, ref),
                      icon: const Icon(Icons.bluetooth_searching),
                      label: const Text('機器を検索して追加'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ResponsiveContent(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            child: ListView.separated(
              itemCount: devices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final device = devices[index];
                final badgeStatus = _badgeStatusFor(device, bleState);
                final isConnected = badgeStatus == BleBadgeStatus.connected;

                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _onDeviceTapped(context, ref, device),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: isConnected
                                ? colorScheme.primaryContainer
                                : colorScheme.surfaceContainerHighest,
                            foregroundColor: isConnected
                                ? colorScheme.onPrimaryContainer
                                : colorScheme.onSurfaceVariant,
                            child: const Icon(Icons.watch_outlined),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  device.name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  device.deviceId,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                BleConnectionBadge(status: badgeStatus),
                              ],
                            ),
                          ),
                          PopupMenuButton<_DeviceMenuAction>(
                            tooltip: 'メニュー',
                            onSelected: (action) {
                              switch (action) {
                                case _DeviceMenuAction.rename:
                                  unawaited(
                                    _onRenameDevice(context, ref, device),
                                  );
                                case _DeviceMenuAction.disconnect:
                                  unawaited(_onDisconnectDevice(context, ref));
                                case _DeviceMenuAction.remove:
                                  unawaited(
                                    _onRemoveDevice(context, ref, device),
                                  );
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: _DeviceMenuAction.rename,
                                child: Text('名前を変更'),
                              ),
                              if (isConnected)
                                const PopupMenuItem(
                                  value: _DeviceMenuAction.disconnect,
                                  child: Text('切断'),
                                ),
                              const PopupMenuItem(
                                value: _DeviceMenuAction.remove,
                                child: Text('登録を解除'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

enum _DeviceMenuAction { rename, disconnect, remove }
