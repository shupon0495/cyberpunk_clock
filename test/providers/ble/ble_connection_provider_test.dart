import 'dart:async';

import 'package:cyberpunk_clock/models/ble/ble_connection_state.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/ble_connection_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_ble/universal_ble.dart'
    show BleConnectionChange, UniversalBleErrorCode, UniversalBleException;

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
      fakeService.connectError = UniversalBleException(
        code: UniversalBleErrorCode.connectionFailed,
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
      const BleConnectionChange(
        deviceId: 'aa:bb',
        isConnected: false,
        error: 'Link lost',
        errorCode: UniversalBleErrorCode.connectionTimeout,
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
}
