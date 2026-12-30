import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_availability_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_availability_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_error_messages.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class BleStatusBanner extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bleState = ref.watch(bleControllerProvider);
    final availabilityAsync = ref.watch(bleAvailabilityProvider);
    final colorScheme = Theme.of(context).colorScheme;

    if (bleState.needsRecovery) {
      final detail = bleState.error != null
          ? bleErrorMessage(bleState.error!)
          : 'BLE 通信の状態が不整合になりました。復旧を実行してください。';
      return Material(
        color: colorScheme.errorContainer,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    detail,
                    style: TextStyle(color: colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () {
                    unawaited(
                      ref.read(bleControllerProvider.notifier).recover(),
                    );
                  },
                  child: const Text('復旧'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (availabilityAsync.hasError) {
      final error = availabilityAsync.error;
      final message = error is BleException
          ? bleErrorMessage(error)
          : 'Bluetooth の状態を取得できませんでした。';
      return Material(
        color: colorScheme.tertiaryContainer,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.bluetooth_disabled,
                  color: colorScheme.onTertiaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(color: colorScheme.onTertiaryContainer),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => ref.invalidate(bleAvailabilityProvider),
                  child: const Text('再確認'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final availability = availabilityAsync.asData?.value;
    if (availability != null &&
        availability != BleAvailabilityState.poweredOn) {
      final message = bleAvailabilityBannerMessage(availability);
      if (message != null) {
        return Material(
          color: colorScheme.tertiaryContainer,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.bluetooth_disabled,
                    color: colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(color: colorScheme.onTertiaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return const SizedBox.shrink();
  }
}
