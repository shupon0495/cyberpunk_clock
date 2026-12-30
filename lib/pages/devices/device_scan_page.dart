import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_phase.dart';
import 'package:cyberpunk_clock/models/ble/ble_scanned_device.dart';
import 'package:cyberpunk_clock/models/ble/ble_transition.dart';
import 'package:cyberpunk_clock/models/ble/registered_device.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/registry/registered_devices_provider.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_error_messages.dart';
import 'package:cyberpunk_clock/widgets/common/responsive_content.dart';
import 'package:cyberpunk_clock/widgets/common/text_input_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class DeviceScanPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<DeviceScanPage> createState() => _DeviceScanPageState();
}

class _DeviceScanPageState extends ConsumerState<DeviceScanPage> {
  late final BleController _bleController;
  bool _isDisposed = false;
  bool _navigatingToHome = false;
  Completer<void>? _pendingTransitionCompleter;

  @override
  void initState() {
    super.initState();
    _bleController = ref.read(bleControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bleState = ref.read(bleControllerProvider);
      final availability = ref.read(bleAvailabilityProvider).asData?.value;
      if (bleState.phase == BlePhase.idle &&
          (availability == null ||
              availability == BleAvailabilityState.poweredOn)) {
        unawaited(_startScan());
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    final pending = _pendingTransitionCompleter;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
    if (!_navigatingToHome) {
      unawaited(_bleController.stopScan());
    }
    super.dispose();
  }

  Future<BleActionDecision> _startScan() async {
    final decision = await _bleController.startScan();
    if (_isDisposed && !_navigatingToHome) {
      unawaited(_bleController.stopScan());
    }
    return decision;
  }

  Future<void> _waitUntilScanTransitionEnds() async {
    bool isScanTransitioning(BlePhase phase) =>
        phase == BlePhase.stoppingScan || phase == BlePhase.startingScan;

    if (!isScanTransitioning(ref.read(bleControllerProvider).phase)) {
      return;
    }

    final completer = Completer<void>();
    _pendingTransitionCompleter = completer;
    final subscription = ref.listenManual(bleControllerProvider, (_, next) {
      if (!isScanTransitioning(next.phase) && !completer.isCompleted) {
        completer.complete();
      }
    });

    try {
      if (!isScanTransitioning(ref.read(bleControllerProvider).phase) &&
          !completer.isCompleted) {
        completer.complete();
      }
      await completer.future;
    } finally {
      subscription.close();
      if (identical(_pendingTransitionCompleter, completer)) {
        _pendingTransitionCompleter = null;
      }
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _onToggleScan() async {
    final bleState = ref.read(bleControllerProvider);
    if (bleState.isScanning) {
      final decision = await _bleController.stopScan();
      if (mounted && decision.isRejected && decision.rejectionReason != null) {
        _showSnackBar(bleRejectionMessage(decision.rejectionReason!));
      }
    } else {
      final decision = await _startScan();
      if (mounted && decision.isRejected && decision.rejectionReason != null) {
        _showSnackBar(bleRejectionMessage(decision.rejectionReason!));
      }
    }
  }

  Future<void> _onSelectDevice(BleScannedDevice device) async {
    final initialName = device.name?.trim().isNotEmpty == true
        ? device.name!.trim()
        : device.displayName;
    final submittedName = await showTextInputDialog(
      context,
      title: '機器を登録',
      subtitle: 'ID: ${device.deviceId}',
      labelText: '登録名',
      initialValue: initialName,
      confirmLabel: '登録して接続',
    );

    if (submittedName == null || !mounted) return;

    final result = await ref
        .read(registeredDevicesControllerProvider.notifier)
        .register(deviceId: device.deviceId, name: submittedName);
    if (!mounted) return;
    if (!result.isSuccess) {
      if (result.error != null) {
        _showSnackBar(registeredDeviceErrorMessage(result.error!));
      }
      return;
    }

    await _waitUntilScanTransitionEnds();
    if (!mounted) return;

    final normalizedId = RegisteredDevice.normalizeDeviceId(device.deviceId);
    final bleState = ref.read(bleControllerProvider);
    final availability = ref.read(bleAvailabilityProvider).asData?.value;
    final decision = evaluateBleTransition(
      state: bleState,
      action: BleUserAction.connect,
      deviceId: normalizedId,
      availability: availability,
    );
    if (decision.isRejected) {
      final reason = decision.rejectionReason;
      _showSnackBar(
        reason != null
            ? '機器を登録しました。${bleRejectionMessage(reason)}'
            : '機器を登録しましたが、接続を開始できませんでした。',
      );
      return;
    }

    _navigatingToHome = true;
    unawaited(_bleController.connect(normalizedId));
    if (mounted) {
      context.go(
        Uri(
          path: '/home',
          queryParameters: {'deviceId': normalizedId},
        ).toString(),
      );
    }
  }

  IconData _rssiIcon(int? rssi) {
    if (rssi == null) return Icons.signal_cellular_alt_1_bar;
    if (rssi >= -60) return Icons.signal_cellular_alt;
    if (rssi >= -80) return Icons.signal_cellular_alt_2_bar;
    return Icons.signal_cellular_alt_1_bar;
  }

  @override
  Widget build(BuildContext context) {
    final bleState = ref.watch(bleControllerProvider);
    final registeredDevices =
        ref.watch(registeredDevicesControllerProvider).asData?.value ??
        const [];
    final registeredIds = {for (final d in registeredDevices) d.deviceId};
    final colorScheme = Theme.of(context).colorScheme;

    final isScanning = bleState.isScanning;
    final isTransitioning =
        bleState.phase == BlePhase.startingScan ||
        bleState.phase == BlePhase.stoppingScan;

    return ResponsiveContent(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  if (isScanning || isTransitioning)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  else
                    Icon(Icons.bluetooth_searching, color: colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isScanning
                          ? '周辺の BLE 機器を検索中…'
                          : isTransitioning
                          ? 'スキャン状態を切り替えています…'
                          : 'スキャン停止中',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: (isTransitioning || bleState.needsRecovery)
                        ? null
                        : _onToggleScan,
                    child: Text(isScanning ? '停止' : '再スキャン'),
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
                padding: const EdgeInsets.all(12),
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
          const SizedBox(height: 12),
          Expanded(
            child: bleState.devices.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.radar,
                          size: 56,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isScanning
                              ? '機器を探しています…'
                              : bleState.hasScanned
                              ? '周辺の機器が見つかりませんでした'
                              : '「再スキャン」を押して周辺機器を検索してください',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(color: colorScheme.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: bleState.devices.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final device = bleState.devices[index];
                      final normalizedId = RegisteredDevice.normalizeDeviceId(
                        device.deviceId,
                      );
                      final isRegistered = registeredIds.contains(normalizedId);

                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: Icon(
                            Icons.bluetooth,
                            color: colorScheme.primary,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  device.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isRegistered) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '登録済み',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color:
                                              colorScheme.onSecondaryContainer,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(device.deviceId),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _rssiIcon(device.rssi),
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              if (device.rssi != null) ...[
                                const SizedBox(width: 4),
                                Text(
                                  '${device.rssi} dBm',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ],
                          ),
                          onTap: () => _onSelectDevice(device),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
