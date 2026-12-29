import 'dart:async';
import 'dart:typed_data';

import 'package:cyberpunk_clock/models/ble/ble_characteristic_property.dart';
import 'package:cyberpunk_clock/models/ble/ble_connection_event.dart';
import 'package:cyberpunk_clock/models/ble/ble_error_code.dart';
import 'package:cyberpunk_clock/models/ble/ble_exception.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_characteristic.dart';
import 'package:cyberpunk_clock/models/ble/ble_gatt_service.dart';
import 'package:cyberpunk_clock/models/ble/ble_timeouts.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_service_provider.dart';
import 'package:cyberpunk_clock/providers/ble/di/ble_timeouts_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/core/ble_controller_provider.dart';
import 'package:cyberpunk_clock/providers/ble/state/gatt/ble_battery_level_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_ble_service.dart';

void main() {
  late FakeBleService fakeService;
  late ProviderContainer container;

  const testTimeouts = BleTimeouts(
    discoverServices: Duration(seconds: 7),
    gattOperation: Duration(seconds: 4),
  );

  setUp(() {
    fakeService = FakeBleService();
    container = ProviderContainer(
      overrides: [
        bleServiceProvider.overrideWithValue(fakeService),
        bleTimeoutsProvider.overrideWithValue(testTimeouts),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await fakeService.dispose();
  });

  Future<void> pumpMicrotasks() async {
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> connectDevice(String deviceId) async {
    await container.read(bleControllerProvider.notifier).connect(deviceId);
  }

  test('returns null without GATT calls when disconnected', () async {
    final values = <AsyncValue<int?>>[];
    final sub = container.listen(
      bleBatteryLevelProvider,
      (_, next) => values.add(next),
      fireImmediately: true,
    );
    addTearDown(sub.close);

    await pumpMicrotasks();

    expect(
      container.read(bleBatteryLevelProvider),
      const AsyncData<int?>(null),
    );
    expect(
      fakeService.callLog.where((c) => c.startsWith('discoverServices')),
      isEmpty,
    );
  });

  test('returns null when Battery Service or Battery Level characteristic is '
      'missing or unsupported', () async {
    await connectDevice('dev-1');
    fakeService.discoveredServices = [
      BleGattService(uuid: '0000180a-0000-1000-8000-00805f9b34fb'),
    ];

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);

    await pumpMicrotasks();
    expect(
      container.read(bleBatteryLevelProvider),
      const AsyncData<int?>(null),
    );
    expect(
      fakeService.lastDiscoverServicesTimeout,
      testTimeouts.discoverServices,
    );

    // Battery Service exists but Battery Level characteristic is missing.
    fakeService.discoveredServices = [
      BleGattService(
        uuid: '0000180f-0000-1000-8000-00805f9b34fb',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a00',
            properties: const [BleCharacteristicProperty.read],
          ),
        ],
      ),
    ];
    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();
    expect(
      container.read(bleBatteryLevelProvider),
      const AsyncData<int?>(null),
    );

    // Characteristic exists but has no read/notify/indicate property.
    fakeService.discoveredServices = [
      BleGattService(
        uuid: '180f',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a19',
            properties: const [BleCharacteristicProperty.write],
          ),
        ],
      ),
    ];
    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();
    expect(
      container.read(bleBatteryLevelProvider),
      const AsyncData<int?>(null),
    );
  });

  test(
    'reads initial battery level once when only read property is supported',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '0000180f-0000-1000-8000-00805f9b34fb',
            characteristics: [
              BleGattCharacteristic(
                uuid: '00002a19-0000-1000-8000-00805f9b34fb',
                properties: const [BleCharacteristicProperty.read],
              ),
            ],
          ),
        ]
        ..readCharacteristicResults['2a19'] = Uint8List.fromList([88]);

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);

      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(88),
      );
      expect(
        fakeService.lastReadCharacteristicTimeout,
        testTimeouts.gattOperation,
      );
      expect(
        fakeService.callLog.any((c) => c.startsWith('subscribe')),
        isFalse,
      );
    },
  );

  test(
    'reads initial value, subscribes to notifications, handles invalid bytes '
    'as null without terminating stream, and tolerates duplicate values',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '0000180f-0000-1000-8000-00805f9b34fb',
            characteristics: [
              BleGattCharacteristic(
                uuid: '00002a19-0000-1000-8000-00805f9b34fb',
                properties: const [
                  BleCharacteristicProperty.read,
                  BleCharacteristicProperty.notify,
                ],
              ),
            ],
          ),
        ]
        ..readCharacteristicResults['2a19'] = Uint8List.fromList([90]);

      final emitted = <int?>[];
      final sub = container.listen(bleBatteryLevelProvider, (_, next) {
        if (next is AsyncData<int?>) {
          emitted.add(next.value);
        }
      });
      addTearDown(sub.close);

      await pumpMicrotasks();

      expect(emitted, [90]);
      expect(
        fakeService.lastSubscribeNotificationsTimeout,
        testTimeouts.gattOperation,
      );

      // Duplicate value (e.g. iOS/macOS read side-effect) is tolerated cleanly.
      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([90]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();
      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(90),
      );

      // Invalid payloads (>100 and empty) emit null without terminating stream.
      fakeService
        ..emitCharacteristicValue(
          'dev-1',
          '2a19',
          Uint8List.fromList([150]),
          serviceUuid: '180f',
        )
        ..emitCharacteristicValue(
          'dev-1',
          '2a19',
          Uint8List(0),
          serviceUuid: '180f',
        );
      await pumpMicrotasks();
      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(null),
      );

      // Subsequent valid updates continue to arrive.
      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([85]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(emitted, [90, null, 85]);
      expect(container.read(bleBatteryLevelProvider).hasError, isFalse);
    },
  );

  test(
    'subscribes to indications when notify is absent and indicate is supported',
    () async {
      await connectDevice('dev-1');
      fakeService.discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.indicate],
            ),
          ],
        ),
      ];

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);

      await pumpMicrotasks();

      expect(
        fakeService.callLog,
        contains('subscribeIndications:dev-1:180f:2a19'),
      );
      expect(
        fakeService.lastSubscribeIndicationsTimeout,
        testTimeouts.gattOperation,
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([64]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(64),
      );
    },
  );

  test('unsubscribes and cancels stream subscription when auto-disposed while '
      'still connected', () async {
    await connectDevice('dev-1');
    fakeService.discoveredServices = [
      BleGattService(
        uuid: '180f',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a19',
            properties: const [BleCharacteristicProperty.notify],
          ),
        ],
      ),
    ];

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    await pumpMicrotasks();

    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isTrue,
    );

    sub.close();
    await pumpMicrotasks();

    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isFalse,
    );
    expect(
      fakeService.callLog,
      contains('unsubscribeCharacteristic:dev-1:180f:2a19'),
    );
    expect(
      fakeService.lastUnsubscribeCharacteristicTimeout,
      testTimeouts.gattOperation,
    );
  });

  test('cancels stream subscription without calling unsubscribe when device '
      'disconnects and returns null', () async {
    await connectDevice('dev-1');
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [
                BleCharacteristicProperty.read,
                BleCharacteristicProperty.notify,
              ],
            ),
          ],
        ),
      ]
      ..readCharacteristicResults['2a19'] = Uint8List.fromList([77]);

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);

    await pumpMicrotasks();
    expect(container.read(bleBatteryLevelProvider), const AsyncData<int?>(77));

    fakeService.emitConnectionChange(
      const BleConnectionEvent(deviceId: 'dev-1', isConnected: false),
    );
    await pumpMicrotasks();

    expect(
      container.read(bleBatteryLevelProvider),
      const AsyncData<int?>(null),
    );
    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isFalse,
    );
    expect(
      fakeService.callLog.any((c) => c.startsWith('unsubscribeCharacteristic')),
      isFalse,
    );
  });

  test('exposes AsyncError when discoverServices fails', () async {
    await connectDevice('dev-1');
    fakeService.discoverServicesError = const BleException(
      code: BleErrorCode.operationTimeout,
      message: 'Discover timed out',
    );

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);

    await pumpMicrotasks();

    final state = container.read(bleBatteryLevelProvider);
    expect(state.hasError, isTrue);
    expect(
      state.error,
      const BleException(
        code: BleErrorCode.operationTimeout,
        message: 'Discover timed out',
      ),
    );
  });

  test(
    'exposes AsyncError when initial read fails and does not subscribe',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [
                  BleCharacteristicProperty.read,
                  BleCharacteristicProperty.notify,
                ],
              ),
            ],
          ),
        ]
        ..readCharacteristicError = const BleException(
          code: BleErrorCode.readFailed,
          message: 'Initial read failed',
        );

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);

      await pumpMicrotasks();

      final state = container.read(bleBatteryLevelProvider);
      expect(state.hasError, isTrue);
      expect(
        state.error,
        const BleException(
          code: BleErrorCode.readFailed,
          message: 'Initial read failed',
        ),
      );
      expect(
        fakeService.callLog.any((c) => c.startsWith('subscribe')),
        isFalse,
      );
    },
  );

  test('cancels valueSubscription and exposes AsyncError when '
      'subscribeNotifications or subscribeIndications fails', () async {
    await connectDevice('dev-1');
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.notify],
            ),
          ],
        ),
      ]
      ..subscribeNotificationsError = const BleException(
        code: BleErrorCode.notSupported,
        message: 'Notify subscribe failed',
      );

    final sub1 = container.listen(bleBatteryLevelProvider, (_, _) {});
    await pumpMicrotasks();

    expect(
      container.read(bleBatteryLevelProvider).error,
      const BleException(
        code: BleErrorCode.notSupported,
        message: 'Notify subscribe failed',
      ),
    );
    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isFalse,
    );
    sub1.close();
    await pumpMicrotasks();

    fakeService
      ..subscribeNotificationsError = null
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.indicate],
            ),
          ],
        ),
      ]
      ..subscribeIndicationsError = const BleException(
        code: BleErrorCode.notSupported,
        message: 'Indicate subscribe failed',
      );

    final sub2 = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub2.close);
    await pumpMicrotasks();

    expect(
      container.read(bleBatteryLevelProvider).error,
      const BleException(
        code: BleErrorCode.notSupported,
        message: 'Indicate subscribe failed',
      ),
    );
    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isFalse,
    );
  });

  test('unsubscribes once immediately on characteristicValueStream error and '
      'does not unsubscribe again on dispose', () async {
    await connectDevice('dev-1');
    fakeService.discoveredServices = [
      BleGattService(
        uuid: '180f',
        characteristics: [
          BleGattCharacteristic(
            uuid: '2a19',
            properties: const [BleCharacteristicProperty.notify],
          ),
        ],
      ),
    ];

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    await pumpMicrotasks();

    fakeService.emitCharacteristicError(
      'dev-1',
      '2a19',
      const BleException(
        code: BleErrorCode.readFailed,
        message: 'Notification stream failed',
      ),
      serviceUuid: '180f',
    );
    await pumpMicrotasks();

    final state = container.read(bleBatteryLevelProvider);
    expect(state.hasError, isTrue);
    expect(
      state.error,
      const BleException(
        code: BleErrorCode.readFailed,
        message: 'Notification stream failed',
      ),
    );
    expect(
      fakeService.hasCharacteristicValueListeners(
        'dev-1',
        '2a19',
        serviceUuid: '180f',
      ),
      isFalse,
    );
    expect(
      fakeService.callLog.where(
        (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
      ),
      hasLength(1),
    );

    // Disposing afterwards must not issue a duplicate unsubscribe.
    sub.close();
    await pumpMicrotasks();

    expect(
      fakeService.callLog.where(
        (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
      ),
      hasLength(1),
    );
  });

  test(
    'terminates with operationTimeout when discoverServices, initial read, or '
    'subscribeNotifications never settles',
    () async {
      const shortTimeouts = BleTimeouts(
        discoverServices: Duration(milliseconds: 20),
        gattOperation: Duration(milliseconds: 20),
      );
      final timeoutContainer = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(fakeService),
          bleTimeoutsProvider.overrideWithValue(shortTimeouts),
        ],
      );
      addTearDown(timeoutContainer.dispose);
      await timeoutContainer
          .read(bleControllerProvider.notifier)
          .connect('dev-1');

      // 1. discoverServices timeout
      final discoverCompleter = Completer<void>();
      addTearDown(() {
        if (!discoverCompleter.isCompleted) discoverCompleter.complete();
      });
      fakeService.discoverServicesCompleter = discoverCompleter;

      final sub1 = timeoutContainer.listen(bleBatteryLevelProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(
        timeoutContainer.read(bleBatteryLevelProvider).error,
        isA<BleException>().having(
          (e) => e.code,
          'code',
          BleErrorCode.operationTimeout,
        ),
      );
      sub1.close();
      await pumpMicrotasks();

      // 2. initial readCharacteristic timeout
      final readCompleter = Completer<void>();
      addTearDown(() {
        if (!readCompleter.isCompleted) readCompleter.complete();
      });
      fakeService
        ..discoverServicesCompleter = null
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [
                  BleCharacteristicProperty.read,
                  BleCharacteristicProperty.notify,
                ],
              ),
            ],
          ),
        ]
        ..readCharacteristicCompleter = readCompleter;

      final sub2 = timeoutContainer.listen(bleBatteryLevelProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(
        timeoutContainer.read(bleBatteryLevelProvider).error,
        isA<BleException>().having(
          (e) => e.code,
          'code',
          BleErrorCode.operationTimeout,
        ),
      );
      sub2.close();
      await pumpMicrotasks();

      // 3. subscribeNotifications timeout also cancels valueSubscription
      final subscribeCompleter = Completer<void>();
      addTearDown(() {
        if (!subscribeCompleter.isCompleted) subscribeCompleter.complete();
      });
      fakeService
        ..readCharacteristicCompleter = null
        ..readCharacteristicResults['2a19'] = Uint8List.fromList([75])
        ..subscribeNotificationsCompleter = subscribeCompleter;

      final sub3 = timeoutContainer.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub3.close);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(
        timeoutContainer.read(bleBatteryLevelProvider).error,
        isA<BleException>().having(
          (e) => e.code,
          'code',
          BleErrorCode.operationTimeout,
        ),
      );
      expect(
        fakeService.hasCharacteristicValueListeners(
          'dev-1',
          '2a19',
          serviceUuid: '180f',
        ),
        isFalse,
      );
    },
  );

  test(
    'handles auto-dispose during discoverServices, readCharacteristic, and '
    'subscribeNotifications without throwing or leaking subscriptions',
    () async {
      await connectDevice('dev-1');
      fakeService.discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [
                BleCharacteristicProperty.read,
                BleCharacteristicProperty.notify,
              ],
            ),
          ],
        ),
      ];

      // 1. Disposed while awaiting discoverServices
      final discoverCompleter = Completer<void>();
      fakeService.discoverServicesCompleter = discoverCompleter;
      final sub1 = container.listen(bleBatteryLevelProvider, (_, _) {});
      await pumpMicrotasks();
      sub1.close();
      await pumpMicrotasks();
      discoverCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.any((c) => c.startsWith('readCharacteristic')),
        isFalse,
      );
      expect(
        fakeService.callLog.any((c) => c.startsWith('subscribe')),
        isFalse,
      );

      // 2. Disposed while awaiting initial readCharacteristic
      final readCompleter = Completer<void>();
      fakeService
        ..discoverServicesCompleter = null
        ..readCharacteristicCompleter = readCompleter;
      final sub2 = container.listen(bleBatteryLevelProvider, (_, _) {});
      await pumpMicrotasks();
      sub2.close();
      await pumpMicrotasks();
      readCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.any((c) => c.startsWith('subscribe')),
        isFalse,
      );

      // 3. Disposed while awaiting subscribeNotifications -> unsubscribes on
      // settlement while still connected.
      final subscribeCompleter = Completer<void>();
      fakeService
        ..readCharacteristicCompleter = null
        ..readCharacteristicResults['2a19'] = Uint8List.fromList([80])
        ..subscribeNotificationsCompleter = subscribeCompleter;
      final sub3 = container.listen(bleBatteryLevelProvider, (_, _) {});
      await pumpMicrotasks();
      sub3.close();
      await pumpMicrotasks();
      subscribeCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog,
        contains('unsubscribeCharacteristic:dev-1:180f:2a19'),
      );
      expect(
        fakeService.hasCharacteristicValueListeners(
          'dev-1',
          '2a19',
          serviceUuid: '180f',
        ),
        isFalse,
      );
    },
  );

  test(
    'swallows unsubscribeCharacteristic failure safely on auto-dispose',
    () async {
      await connectDevice('dev-1');
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..unsubscribeCharacteristicError = const BleException(
          code: BleErrorCode.writeFailed,
          message: 'Unsubscribe failed',
        );

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      await pumpMicrotasks();

      expect(sub.close, returnsNormally);
      await pumpMicrotasks();

      expect(
        fakeService.callLog,
        contains('unsubscribeCharacteristic:dev-1:180f:2a19'),
      );
    },
  );

  test(
    'does not unsubscribe replacement instance when old pending subscribe '
    'settles after replacement has already subscribed',
    () async {
      await connectDevice('dev-1');
      final firstSubscribe = Completer<void>();
      final secondSubscribe = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..subscribeNotificationsCompleters.addAll([
          firstSubscribe,
          secondSubscribe,
        ]);

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpMicrotasks();

      // Invalidate while first subscribe is still pending -> replacement starts
      // and completes its subscribe before the old one settles.
      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();
      secondSubscribe.complete();
      await pumpMicrotasks();

      // Old subscribe now settles late; it must not disable replacement CCCD.
      firstSubscribe.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.any((c) => c.startsWith('unsubscribeCharacteristic')),
        isFalse,
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([73]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(73),
      );
    },
  );

  test(
    'serializes replacement subscribe behind late unsubscribe when old '
    'subscribe settles while replacement is still discovering services',
    () async {
      await connectDevice('dev-1');
      final firstSubscribe = Completer<void>();
      final secondDiscover = Completer<void>();
      final lateUnsubscribe = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..subscribeNotificationsCompleters.add(firstSubscribe)
        ..unsubscribeCharacteristicCompleter = lateUnsubscribe;

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpMicrotasks();

      // Replacement starts and pauses in discoverServices.
      fakeService.discoverServicesCompleter = secondDiscover;
      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();

      // Old subscribe settles before replacement acquires ownership -> triggers
      // late unsubscribe tracked by the registry.
      firstSubscribe.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      // Replacement finishes discoverServices, but must wait for late
      // unsubscribe to finish before calling subscribeNotifications.
      secondDiscover.complete();
      await pumpMicrotasks();
      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      lateUnsubscribe.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(2),
      );
      expect(
        fakeService.callLog.lastIndexOf(
          'subscribeNotifications:dev-1:180f:2a19',
        ),
        greaterThan(
          fakeService.callLog.lastIndexOf(
            'unsubscribeCharacteristic:dev-1:180f:2a19',
          ),
        ),
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([61]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(61),
      );
    },
  );

  test(
    'waits for previous onDispose unsubscribe to settle before replacement '
    'subscribes on invalidate',
    () async {
      await connectDevice('dev-1');
      final unsubscribeCompleter = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpMicrotasks();

      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();

      // Unsubscribe started, replacement must wait before subscribing again.
      expect(
        fakeService.callLog.where(
          (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
        ),
        hasLength(1),
      );
      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      unsubscribeCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(2),
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([55]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(55),
      );
    },
  );

  test(
    'waits for onError unsubscribe to settle before replacement subscribes '
    'on immediate invalidate',
    () async {
      await connectDevice('dev-1');
      final unsubscribeCompleter = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpMicrotasks();

      fakeService.emitCharacteristicError(
        'dev-1',
        '2a19',
        const BleException(
          code: BleErrorCode.readFailed,
          message: 'Stream error',
        ),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      // Immediately retry while onError unsubscribe is still in flight.
      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      unsubscribeCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(2),
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([95]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(95),
      );
    },
  );

  test(
    'does not subscribe when replacement is auto-disposed while waiting for '
    'pending unsubscribe cleanup',
    () async {
      await connectDevice('dev-1');
      final unsubscribeCompleter = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      await pumpMicrotasks();

      // Trigger onDispose unsubscribe, then immediately recreate and dispose
      // replacement before cleanup completes.
      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();
      sub.close();
      await pumpMicrotasks();

      unsubscribeCompleter.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(1),
      );
    },
  );

  test('does not unsubscribe replacement instance when old pending subscribe '
      'settles after replacement has already subscribed', () async {
    await connectDevice('dev-1');
    final firstSubscribe = Completer<void>();
    final secondSubscribe = Completer<void>();
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.notify],
            ),
          ],
        ),
      ]
      ..subscribeNotificationsCompleters.addAll([
        firstSubscribe,
        secondSubscribe,
      ]);

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpMicrotasks();

    // Invalidate while first subscribe is still pending -> replacement starts
    // and completes its subscribe before the old one settles.
    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();
    secondSubscribe.complete();
    await pumpMicrotasks();

    // Old subscribe now settles late; it must not disable replacement CCCD.
    firstSubscribe.complete();
    await pumpMicrotasks();

    expect(
      fakeService.callLog.any((c) => c.startsWith('unsubscribeCharacteristic')),
      isFalse,
    );

    fakeService.emitCharacteristicValue(
      'dev-1',
      '2a19',
      Uint8List.fromList([73]),
      serviceUuid: '180f',
    );
    await pumpMicrotasks();

    expect(container.read(bleBatteryLevelProvider), const AsyncData<int?>(73));
  });

  test(
    'serializes replacement subscribe behind late unsubscribe when old '
    'subscribe settles while replacement is still discovering services',
    () async {
      await connectDevice('dev-1');
      final firstSubscribe = Completer<void>();
      final secondDiscover = Completer<void>();
      final lateUnsubscribe = Completer<void>();
      fakeService
        ..discoveredServices = [
          BleGattService(
            uuid: '180f',
            characteristics: [
              BleGattCharacteristic(
                uuid: '2a19',
                properties: const [BleCharacteristicProperty.notify],
              ),
            ],
          ),
        ]
        ..subscribeNotificationsCompleters.add(firstSubscribe)
        ..unsubscribeCharacteristicCompleter = lateUnsubscribe;

      final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
      addTearDown(sub.close);
      await pumpMicrotasks();

      // Replacement starts and pauses in discoverServices.
      fakeService.discoverServicesCompleter = secondDiscover;
      container.invalidate(bleBatteryLevelProvider);
      await pumpMicrotasks();

      // Old subscribe settles before replacement acquires ownership -> triggers
      // late unsubscribe tracked by the registry.
      firstSubscribe.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      // Replacement finishes discoverServices, but must wait for late
      // unsubscribe to finish before calling subscribeNotifications.
      secondDiscover.complete();
      await pumpMicrotasks();
      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(1),
      );

      lateUnsubscribe.complete();
      await pumpMicrotasks();

      expect(
        fakeService.callLog.where(
          (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
        ),
        hasLength(2),
      );
      expect(
        fakeService.callLog.lastIndexOf(
          'subscribeNotifications:dev-1:180f:2a19',
        ),
        greaterThan(
          fakeService.callLog.lastIndexOf(
            'unsubscribeCharacteristic:dev-1:180f:2a19',
          ),
        ),
      );

      fakeService.emitCharacteristicValue(
        'dev-1',
        '2a19',
        Uint8List.fromList([61]),
        serviceUuid: '180f',
      );
      await pumpMicrotasks();

      expect(
        container.read(bleBatteryLevelProvider),
        const AsyncData<int?>(61),
      );
    },
  );

  test('waits for previous onDispose unsubscribe to settle before replacement '
      'subscribes on invalidate', () async {
    await connectDevice('dev-1');
    final unsubscribeCompleter = Completer<void>();
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.notify],
            ),
          ],
        ),
      ]
      ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpMicrotasks();

    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();

    // Unsubscribe started, replacement must wait before subscribing again.
    expect(
      fakeService.callLog.where(
        (c) => c == 'unsubscribeCharacteristic:dev-1:180f:2a19',
      ),
      hasLength(1),
    );
    expect(
      fakeService.callLog.where(
        (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
      ),
      hasLength(1),
    );

    unsubscribeCompleter.complete();
    await pumpMicrotasks();

    expect(
      fakeService.callLog.where(
        (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
      ),
      hasLength(2),
    );

    fakeService.emitCharacteristicValue(
      'dev-1',
      '2a19',
      Uint8List.fromList([55]),
      serviceUuid: '180f',
    );
    await pumpMicrotasks();

    expect(container.read(bleBatteryLevelProvider), const AsyncData<int?>(55));
  });

  test('waits for onError unsubscribe to settle before replacement subscribes '
      'on immediate invalidate', () async {
    await connectDevice('dev-1');
    final unsubscribeCompleter = Completer<void>();
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.notify],
            ),
          ],
        ),
      ]
      ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    addTearDown(sub.close);
    await pumpMicrotasks();

    fakeService.emitCharacteristicError(
      'dev-1',
      '2a19',
      const BleException(
        code: BleErrorCode.readFailed,
        message: 'Stream error',
      ),
      serviceUuid: '180f',
    );
    await pumpMicrotasks();

    // Immediately retry while onError unsubscribe is still in flight.
    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();

    expect(
      fakeService.callLog.where(
        (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
      ),
      hasLength(1),
    );

    unsubscribeCompleter.complete();
    await pumpMicrotasks();

    expect(
      fakeService.callLog.where(
        (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
      ),
      hasLength(2),
    );

    fakeService.emitCharacteristicValue(
      'dev-1',
      '2a19',
      Uint8List.fromList([95]),
      serviceUuid: '180f',
    );
    await pumpMicrotasks();

    expect(container.read(bleBatteryLevelProvider), const AsyncData<int?>(95));
  });

  test('does not subscribe when replacement is auto-disposed while waiting for '
      'pending unsubscribe cleanup', () async {
    await connectDevice('dev-1');
    final unsubscribeCompleter = Completer<void>();
    fakeService
      ..discoveredServices = [
        BleGattService(
          uuid: '180f',
          characteristics: [
            BleGattCharacteristic(
              uuid: '2a19',
              properties: const [BleCharacteristicProperty.notify],
            ),
          ],
        ),
      ]
      ..unsubscribeCharacteristicCompleter = unsubscribeCompleter;

    final sub = container.listen(bleBatteryLevelProvider, (_, _) {});
    await pumpMicrotasks();

    // Trigger onDispose unsubscribe, then immediately recreate and dispose
    // replacement before cleanup completes.
    container.invalidate(bleBatteryLevelProvider);
    await pumpMicrotasks();
    sub.close();
    await pumpMicrotasks();

    unsubscribeCompleter.complete();
    await pumpMicrotasks();

    expect(
      fakeService.callLog.where(
        (c) => c == 'subscribeNotifications:dev-1:180f:2a19',
      ),
      hasLength(1),
    );
  });
}
