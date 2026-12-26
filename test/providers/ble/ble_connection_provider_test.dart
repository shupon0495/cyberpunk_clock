import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_state.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/ble_connection_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ble_service.dart';

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  setUp(() {
    fakeService = FakeBleService();
    container = ProviderContainer(
      overrides: [bleServiceProvider.overrideWithValue(fakeService)],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  test('starts in disconnected state', () {
    final state = container.read(bleConnectionProvider);
    expect(state, const BleConnectionState());
    expect(state.status, BleConnectionStatus.disconnected);
    expect(state.deviceId, isNull);
    expect(state.errorMessage, isNull);
  });

  test('transitions connecting -> connected on connect', () async {
    final completer = Completer<void>();
    fakeService.connectCompleter = completer;

    final connectFuture = container
        .read(bleConnectionProvider.notifier)
        .connect('aa:bb');
    await Future<void>.delayed(Duration.zero);

    final connectingState = container.read(bleConnectionProvider);
    expect(connectingState.status, BleConnectionStatus.connecting);
    expect(connectingState.deviceId, 'aa:bb');

    completer.complete();
    await connectFuture;

    final connectedState = container.read(bleConnectionProvider);
    expect(connectedState.status, BleConnectionStatus.connected);
    expect(connectedState.deviceId, 'aa:bb');
    expect(connectedState.errorMessage, isNull);
  });

  test('ignores duplicate connect to the same device', () async {
    final notifier = container.read(bleConnectionProvider.notifier);
    await notifier.connect('aa:bb');
    await notifier.connect('aa:bb');

    expect(fakeService.connectedDeviceIds, ['aa:bb']);
  });

  test('disconnects current device before connecting another', () async {
    final notifier = container.read(bleConnectionProvider.notifier);
    await notifier.connect('aa:bb');
    await notifier.connect('cc:dd');

    expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
    expect(fakeService.connectedDeviceIds, ['aa:bb', 'cc:dd']);

    final state = container.read(bleConnectionProvider);
    expect(state.status, BleConnectionStatus.connected);
    expect(state.deviceId, 'cc:dd');
  });

  test(
    'returns to disconnected with errorMessage when connect fails',
    () async {
      fakeService.connectError = const BleException(
        code: 'connectionFailed',
        message: 'Connection failed',
      );

      await container.read(bleConnectionProvider.notifier).connect('aa:bb');

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.disconnected);
      expect(state.deviceId, isNull);
      expect(state.errorMessage, 'Connection failed');
    },
  );

  test('transitions disconnecting -> disconnected on disconnect', () async {
    final notifier = container.read(bleConnectionProvider.notifier);
    await notifier.connect('aa:bb');

    final completer = Completer<void>();
    fakeService.disconnectCompleter = completer;

    final disconnectFuture = notifier.disconnect();
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(bleConnectionProvider).status,
      BleConnectionStatus.disconnecting,
    );

    completer.complete();
    await disconnectFuture;

    final state = container.read(bleConnectionProvider);
    expect(state.status, BleConnectionStatus.disconnected);
    expect(state.deviceId, isNull);
    expect(state.errorMessage, isNull);
  });

  test('disconnect does nothing when already disconnected', () async {
    await container.read(bleConnectionProvider.notifier).disconnect();
    expect(fakeService.disconnectedDeviceIds, isEmpty);
  });

  test('handles unexpected disconnect event from stream', () async {
    await container.read(bleConnectionProvider.notifier).connect('aa:bb');

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorMessage: 'Link lost',
        errorCode: 'connectionTimeout',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final state = container.read(bleConnectionProvider);
    expect(state.status, BleConnectionStatus.disconnected);
    expect(state.deviceId, isNull);
    expect(state.errorMessage, 'Link lost');
  });

  test('keeps connection state alive after listener is closed', () async {
    final sub = container.listen(bleConnectionProvider, (_, _) {});
    await container.read(bleConnectionProvider.notifier).connect('aa:bb');
    sub.close();

    await Future<void>.delayed(Duration.zero);

    final state = container.read(bleConnectionProvider);
    expect(state.status, BleConnectionStatus.connected);
    expect(state.deviceId, 'aa:bb');
  });

  test('ignores connect completion after disconnect superseded it', () async {
    final completer = Completer<void>();
    fakeService.connectCompleter = completer;
    final notifier = container.read(bleConnectionProvider.notifier);

    final connectFuture = notifier.connect('aa:bb');
    await Future<void>.delayed(Duration.zero);

    await notifier.disconnect();
    expect(
      container.read(bleConnectionProvider).status,
      BleConnectionStatus.disconnected,
    );

    completer.complete();
    await connectFuture;

    final state = container.read(bleConnectionProvider);
    expect(state.status, BleConnectionStatus.disconnected);
    expect(state.deviceId, isNull);
    // Late-established native connection should be disconnected for cleanup.
    expect(fakeService.disconnectedDeviceIds, ['aa:bb', 'aa:bb']);
  });

  test(
    'disconnects superseded native connection when switching devices',
    () async {
      final firstCompleter = Completer<void>();
      fakeService.connectCompleters['aa:bb'] = firstCompleter;
      final notifier = container.read(bleConnectionProvider.notifier);

      final firstConnect = notifier.connect('aa:bb');
      await Future<void>.delayed(Duration.zero);

      await notifier.connect('cc:dd');
      expect(container.read(bleConnectionProvider).deviceId, 'cc:dd');

      firstCompleter.complete();
      await firstConnect;

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.connected);
      expect(state.deviceId, 'cc:dd');
      expect(fakeService.disconnectedDeviceIds, ['aa:bb', 'aa:bb']);
    },
  );

  test(
    'ignores superseded connect completion and error when switching devices',
    () async {
      final firstCompleter = Completer<void>();
      final secondCompleter = Completer<void>();
      fakeService.connectCompleters['aa:bb'] = firstCompleter;
      fakeService.connectCompleters['cc:dd'] = secondCompleter;
      fakeService.connectErrors['aa:bb'] = const BleException(
        code: 'connectionFailed',
        message: 'Old connect failed',
      );
      final notifier = container.read(bleConnectionProvider.notifier);

      final firstConnect = notifier.connect('aa:bb');
      await Future<void>.delayed(Duration.zero);

      final secondConnect = notifier.connect('cc:dd');
      await Future<void>.delayed(Duration.zero);
      secondCompleter.complete();
      await secondConnect;

      firstCompleter.complete();
      await firstConnect;

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.connected);
      expect(state.deviceId, 'cc:dd');
      expect(state.errorMessage, isNull);

      // Verify the new device's connection subscription is still active.
      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'cc:dd',
          isConnected: false,
          errorMessage: 'Link lost',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final afterDisconnect = container.read(bleConnectionProvider);
      expect(afterDisconnect.status, BleConnectionStatus.disconnected);
      expect(afterDisconnect.errorMessage, 'Link lost');
    },
  );

  test(
    'preserves target and restores monitoring when disconnect fails',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('aa:bb');

      fakeService.disconnectError = const BleException(
        code: 'failed',
        message: 'Disconnect failed',
      );
      await notifier.disconnect();

      final failedState = container.read(bleConnectionProvider);
      expect(failedState.status, BleConnectionStatus.connected);
      expect(failedState.deviceId, 'aa:bb');
      expect(failedState.errorMessage, 'Disconnect failed');

      // Retrying disconnect should still target the preserved deviceId.
      fakeService.disconnectError = null;
      await notifier.disconnect();

      expect(fakeService.disconnectedDeviceIds, ['aa:bb', 'aa:bb']);
      final disconnectedState = container.read(bleConnectionProvider);
      expect(disconnectedState.status, BleConnectionStatus.disconnected);
      expect(disconnectedState.deviceId, isNull);
    },
  );

  test(
    'restores connection event monitoring after disconnect failure',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('aa:bb');

      fakeService.disconnectError = const BleException(
        code: 'failed',
        message: 'Disconnect failed',
      );
      await notifier.disconnect();

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorMessage: 'Link dropped',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.disconnected);
      expect(state.deviceId, isNull);
      expect(state.errorMessage, 'Link dropped');
    },
  );

  test(
    'normalizes uppercase deviceId so lowercase connection events are handled',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('AA:BB');

      expect(container.read(bleConnectionProvider).deviceId, 'aa:bb');

      // Duplicate connect with different casing should be ignored.
      await notifier.connect('aa:bb');
      expect(fakeService.connectedDeviceIds, ['aa:bb']);

      fakeService.emitConnectionChange(
        const BleConnectionEvent(
          deviceId: 'aa:bb',
          isConnected: false,
          errorMessage: 'Link lost',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.disconnected);
      expect(state.deviceId, isNull);
      expect(state.errorMessage, 'Link lost');
    },
  );

  test(
    'waits for in-flight disconnect before reconnecting to the same device',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('aa:bb');

      final disconnectCompleter = Completer<void>();
      fakeService.disconnectCompleter = disconnectCompleter;

      final disconnectFuture = notifier.disconnect();
      await Future<void>.delayed(Duration.zero);

      final reconnectFuture = notifier.connect('aa:bb');
      await Future<void>.delayed(Duration.zero);

      // Reconnect must wait until the in-flight disconnect finishes.
      expect(fakeService.connectedDeviceIds, ['aa:bb']);

      disconnectCompleter.complete();
      fakeService.disconnectCompleter = null;
      await disconnectFuture;
      await reconnectFuture;

      expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
      expect(fakeService.connectedDeviceIds, ['aa:bb', 'aa:bb']);
      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.connected);
      expect(state.deviceId, 'aa:bb');
    },
  );

  test(
    'cancels pending device switch when disconnect is requested mid-switch',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('aa:bb');

      final disconnectCompleter = Completer<void>();
      fakeService.disconnectCompleter = disconnectCompleter;

      final switchFuture = notifier.connect('cc:dd');
      await Future<void>.delayed(Duration.zero);

      final disconnectFuture = notifier.disconnect();
      await Future<void>.delayed(Duration.zero);

      disconnectCompleter.complete();
      fakeService.disconnectCompleter = null;
      await switchFuture;
      await disconnectFuture;

      expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
      expect(fakeService.connectedDeviceIds, ['aa:bb']);
      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.disconnected);
      expect(state.deviceId, isNull);
    },
  );

  test(
    'preserves active target when connectionChangeStream emits an error',
    () async {
      final notifier = container.read(bleConnectionProvider.notifier);
      await notifier.connect('aa:bb');

      fakeService.emitConnectionError(
        'aa:bb',
        const BleException(
          code: 'connectionTimeout',
          message: 'Connection stream error',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final state = container.read(bleConnectionProvider);
      expect(state.status, BleConnectionStatus.connected);
      expect(state.deviceId, 'aa:bb');
      expect(state.errorMessage, 'Connection stream error');

      // Target must still be disconnectable after a monitoring error.
      await notifier.disconnect();
      expect(fakeService.disconnectedDeviceIds, ['aa:bb']);
      expect(container.read(bleConnectionProvider), const BleConnectionState());
    },
  );

  test('keeps monitoring connection events after a stream error', () async {
    await container.read(bleConnectionProvider.notifier).connect('aa:bb');

    fakeService.emitConnectionError(
      'aa:bb',
      const BleException(
        code: 'connectionTimeout',
        message: 'Transient stream error',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(bleConnectionProvider).errorMessage,
      'Transient stream error',
    );

    fakeService.emitConnectionChange(
      const BleConnectionEvent(
        deviceId: 'aa:bb',
        isConnected: false,
        errorMessage: 'Link dropped',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    final disconnectedState = container.read(bleConnectionProvider);
    expect(disconnectedState.status, BleConnectionStatus.disconnected);
    expect(disconnectedState.deviceId, isNull);
    expect(disconnectedState.errorMessage, 'Link dropped');
  });
}
