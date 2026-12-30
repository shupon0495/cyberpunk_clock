import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_device_info.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/derived/connected_registered_device_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/gatt/ble_battery_level_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/gatt/ble_device_info_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_connection_badge.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_error_messages.dart';
import 'package:cyberpunk_clock/widgets/common/responsive_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends ConsumerWidget {
  const new({this.initialDeviceId, super.key});

  final String? initialDeviceId;

  String? _resolveTargetDeviceId(String? bleDeviceId) {
    final raw = initialDeviceId ?? bleDeviceId;
    if (raw == null) return null;
    final normalized = RegisteredDevice.normalizeDeviceId(raw);
    return normalized.isEmpty ? null : normalized;
  }

  RegisteredDevice? _findRegisteredDevice(
    List<RegisteredDevice> devices,
    String? deviceId,
  ) {
    if (deviceId == null) return null;
    for (final device in devices) {
      if (device.deviceId == deviceId) {
        return device;
      }
    }
    return null;
  }

  BleBadgeStatus _badgeStatus(BlePhase phase, bool isTargetActive) {
    if (!isTargetActive) return BleBadgeStatus.disconnected;
    return switch (phase) {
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

  Future<void> _onDisconnect(BuildContext context, WidgetRef ref) async {
    final decision = await ref
        .read(bleControllerProvider.notifier)
        .disconnect();
    if (!context.mounted) return;
    if (decision.isRejected && decision.rejectionReason != null) {
      _showSnackBar(context, bleRejectionMessage(decision.rejectionReason!));
      return;
    }
    final afterState = ref.read(bleControllerProvider);
    if (afterState.phase != BlePhase.idle && afterState.error != null) {
      _showSnackBar(context, bleErrorMessage(afterState.error!));
    }
  }

  Future<void> _onReconnect(
    BuildContext context,
    WidgetRef ref,
    String targetDeviceId,
  ) async {
    final bleState = ref.read(bleControllerProvider);
    final availability = ref.read(bleAvailabilityProvider).asData?.value;
    final decision = evaluateBleTransition(
      state: bleState,
      action: BleUserAction.connect,
      deviceId: targetDeviceId,
      availability: availability,
    );
    if (decision.isRejected && decision.rejectionReason != null) {
      _showSnackBar(context, bleRejectionMessage(decision.rejectionReason!));
      return;
    }
    await ref.read(bleControllerProvider.notifier).connect(targetDeviceId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bleState = ref.watch(bleControllerProvider);
    final connectedRegistered = ref.watch(connectedRegisteredDeviceProvider);
    final registeredDevices =
        ref.watch(registeredDevicesControllerProvider).asData?.value ??
        const [];

    final targetDeviceId = _resolveTargetDeviceId(bleState.deviceId);
    final activeBleId = bleState.deviceId == null
        ? null
        : RegisteredDevice.normalizeDeviceId(bleState.deviceId!);
    final isTargetActive =
        targetDeviceId != null && activeBleId == targetDeviceId;
    final isConnected = isTargetActive && bleState.phase == BlePhase.connected;
    final isConnecting =
        isTargetActive && bleState.phase == BlePhase.connecting;
    final isDisconnecting =
        isTargetActive && bleState.phase == BlePhase.disconnecting;

    final registered =
        (isConnected ? connectedRegistered : null) ??
        _findRegisteredDevice(registeredDevices, targetDeviceId);

    final deviceName = registered?.name ?? targetDeviceId ?? '機器未選択';
    final colorScheme = Theme.of(context).colorScheme;

    if (targetDeviceId == null) {
      return ResponsiveContent(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.watch_off_outlined,
                size: 64,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                '接続する機器が選択されていません',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.go('/devices'),
                icon: const Icon(Icons.devices),
                label: const Text('機器一覧へ戻る'),
              ),
            ],
          ),
        ),
      );
    }

    return ResponsiveContent(
      child: ListView(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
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
                              deviceName,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              targetDeviceId,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      BleConnectionBadge(
                        status: _badgeStatus(bleState.phase, isTargetActive),
                      ),
                      const Spacer(),
                      if (isConnected)
                        OutlinedButton.icon(
                          onPressed: () {
                            unawaited(_onDisconnect(context, ref));
                          },
                          icon: const Icon(Icons.link_off),
                          label: const Text('切断'),
                        )
                      else if (isConnecting || isDisconnecting)
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      else
                        FilledButton.icon(
                          onPressed: bleState.needsRecovery || bleState.isBusy
                              ? null
                              : () {
                                  unawaited(
                                    _onReconnect(context, ref, targetDeviceId),
                                  );
                                },
                          icon: const Icon(Icons.bluetooth_connected),
                          label: const Text('再接続'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (bleState.error != null) ...[
            const SizedBox(height: 12),
            Card(
              color: colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: colorScheme.onErrorContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        bleErrorMessage(bleState.error!),
                        style: TextStyle(color: colorScheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (isConnecting)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('時計に接続しています…'),
                  ],
                ),
              ),
            )
          else if (isConnected) ...[
            const _BatterySection(),
            const SizedBox(height: 12),
            const _DeviceInfoSection(),
            const SizedBox(height: 12),
            const _ClockSettingsPlaceholder(),
          ] else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      Icons.bluetooth_disabled,
                      size: 40,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '時計と接続されていません',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'バッテリー残量や設定を確認するには再接続してください。',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => context.go('/devices'),
                      child: const Text('機器一覧へ戻る'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BatterySection extends ConsumerWidget {
  const new();

  IconData _batteryIcon(int level) {
    if (level >= 90) return Icons.battery_full;
    if (level >= 60) return Icons.battery_5_bar;
    if (level >= 30) return Icons.battery_3_bar;
    if (level >= 15) return Icons.battery_1_bar;
    return Icons.battery_alert;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batteryAsync = ref.watch(bleBatteryLevelProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'バッテリー残量',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '再読み込み',
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: () => ref.invalidate(bleBatteryLevelProvider),
                ),
              ],
            ),
            const SizedBox(height: 8),
            batteryAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Row(
                children: [
                  Icon(Icons.error_outline, color: colorScheme.error, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error is BleException
                          ? bleErrorMessage(error)
                          : 'バッテリー残量の取得に失敗しました。',
                    ),
                  ),
                ],
              ),
              data: (level) {
                if (level == null) {
                  return Text(
                    'この機器はバッテリー情報の取得に対応していません。',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  );
                }
                final clamped = level.clamp(0, 100);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _batteryIcon(clamped),
                          color: clamped <= 15
                              ? colorScheme.error
                              : colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$clamped%',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: clamped / 100),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceInfoSection extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final infoAsync = ref.watch(bleDeviceInfoProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'デバイス情報',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  tooltip: '再読み込み',
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: () => ref.invalidate(bleDeviceInfoProvider),
                ),
              ],
            ),
            const SizedBox(height: 8),
            infoAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Row(
                children: [
                  Icon(Icons.error_outline, color: colorScheme.error, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      error is BleException
                          ? bleErrorMessage(error)
                          : 'デバイス情報の取得に失敗しました。',
                    ),
                  ),
                ],
              ),
              data: (info) {
                if (info == null || info.isEmpty) {
                  return Text(
                    '取得可能なデバイス情報はありません。',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  );
                }
                return _DeviceInfoTable(info: info);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceInfoTable extends StatelessWidget {
  const new({required this.info});

  final BleDeviceInfo info;

  @override
  Widget build(BuildContext context) {
    final entries = <(String, String?)>[
      ('メーカー', info.manufacturerName),
      ('モデル番号', info.modelNumber),
      ('シリアル番号', info.serialNumber),
      ('ハードウェア', info.hardwareRevision),
      ('ファームウェア', info.firmwareRevision),
      ('ソフトウェア', info.softwareRevision),
    ].where((entry) => entry.$2 != null).toList();

    return Column(
      children: [
        for (final (label, value) in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    value!,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ClockSettingsPlaceholder extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.tune, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '時計本体の設定',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '時刻同期・表示モード・輝度などのカスタマイズ項目は、カスタム BLE 仕様の確定後にここへ追加されます。',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
