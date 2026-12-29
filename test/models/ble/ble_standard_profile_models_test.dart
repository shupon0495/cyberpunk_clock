import 'dart:convert';
import 'dart:typed_data';

import 'package:cyberpunk_clock/models/ble/ble_device_info.dart';
import 'package:cyberpunk_clock/models/ble/ble_standard_uuids.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BleStandardUuids', () {
    test('expands 16-bit and 32-bit short UUIDs to 128-bit lowercase', () {
      expect(
        BleStandardUuids.normalizeUuid('180F'),
        '0000180f-0000-1000-8000-00805f9b34fb',
      );
      expect(
        BleStandardUuids.normalizeUuid('  00002A19  '),
        '00002a19-0000-1000-8000-00805f9b34fb',
      );
      expect(
        BleStandardUuids.normalizeUuid('0000180A-0000-1000-8000-00805F9B34FB'),
        '0000180a-0000-1000-8000-00805f9b34fb',
      );
    });

    test('matches short and full UUIDs regardless of case and whitespace', () {
      expect(
        BleStandardUuids.isSameUuid(
          BleStandardUuids.batteryService,
          '0000180F-0000-1000-8000-00805F9B34FB',
        ),
        isTrue,
      );
      expect(
        BleStandardUuids.isSameUuid(
          ' 2A19 ',
          '00002a19-0000-1000-8000-00805f9b34fb',
        ),
        isTrue,
      );
      expect(
        BleStandardUuids.isSameUuid(
          BleStandardUuids.batteryService,
          BleStandardUuids.deviceInformationService,
        ),
        isFalse,
      );
      expect(BleStandardUuids.isSameUuid('', ''), isFalse);
      expect(BleStandardUuids.isSameUuid('   ', '   '), isFalse);
    });
  });

  group('decodeBleBatteryLevel', () {
    test('returns 0..100 for valid payloads using first byte', () {
      expect(decodeBleBatteryLevel(Uint8List.fromList([0])), 0);
      expect(decodeBleBatteryLevel(Uint8List.fromList([75])), 75);
      expect(decodeBleBatteryLevel(Uint8List.fromList([100])), 100);
      expect(decodeBleBatteryLevel(Uint8List.fromList([42, 99])), 42);
    });

    test('returns null for empty or out-of-range payloads', () {
      expect(decodeBleBatteryLevel(Uint8List(0)), isNull);
      expect(decodeBleBatteryLevel(Uint8List.fromList([101])), isNull);
      expect(decodeBleBatteryLevel(Uint8List.fromList([255])), isNull);
    });
  });

  group('decodeBleUtf8String', () {
    test('decodes UTF-8 and strips trailing NULs and surrounding spaces', () {
      expect(
        decodeBleUtf8String(Uint8List.fromList(utf8.encode('KEIKO Clock'))),
        'KEIKO Clock',
      );
      expect(
        decodeBleUtf8String(
          Uint8List.fromList([...utf8.encode('v1.2.3'), 0, 0]),
        ),
        'v1.2.3',
      );
      expect(
        decodeBleUtf8String(
          Uint8List.fromList([...utf8.encode('  Model-X  '), 0, 0x20, 0]),
        ),
        'Model-X',
      );
    });

    test('returns null for empty, whitespace-only, or NUL-only payloads', () {
      expect(decodeBleUtf8String(Uint8List(0)), isNull);
      expect(decodeBleUtf8String(Uint8List.fromList([0, 0, 0])), isNull);
      expect(
        decodeBleUtf8String(Uint8List.fromList(utf8.encode('   \n\t '))),
        isNull,
      );
    });

    test('handles malformed UTF-8 sequences without throwing', () {
      final result = decodeBleUtf8String(
        Uint8List.fromList([0xff, 0xfe, 0x41]),
      );
      expect(result, isNotNull);
      expect(result, endsWith('A'));
    });
  });

  group('BleDeviceInfo', () {
    test('supports equality, hashCode, isEmpty/isNotEmpty, and toString', () {
      const empty = BleDeviceInfo();
      const infoA = BleDeviceInfo(
        manufacturerName: 'KEIKO Labs',
        modelNumber: 'K-01',
        serialNumber: 'SN123',
        hardwareRevision: 'HW1',
        firmwareRevision: 'FW2',
        softwareRevision: 'SW3',
      );
      const infoB = BleDeviceInfo(
        manufacturerName: 'KEIKO Labs',
        modelNumber: 'K-01',
        serialNumber: 'SN123',
        hardwareRevision: 'HW1',
        firmwareRevision: 'FW2',
        softwareRevision: 'SW3',
      );
      const infoC = BleDeviceInfo(manufacturerName: 'Other');

      expect(empty.isEmpty, isTrue);
      expect(empty.isNotEmpty, isFalse);
      expect(infoA.isEmpty, isFalse);
      expect(infoA.isNotEmpty, isTrue);
      expect(infoA, infoB);
      expect(infoA.hashCode, infoB.hashCode);
      expect(infoA, isNot(infoC));
      expect(infoA.toString(), contains('KEIKO Labs'));
      expect(infoA.toString(), contains('K-01'));
    });
  });
}
