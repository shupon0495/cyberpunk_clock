import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final universalBleImportPattern = RegExp(
    r'''^\s*(import|export)\s+['"]package:universal_ble/''',
    multiLine: true,
  );
  final bleServiceImportPattern = RegExp(
    r'''^\s*(import|export)\s+['"]package:cyberpunk_clock/services/ble_service\.dart['"]''',
    multiLine: true,
  );
  final bleServiceInstantiationPattern = RegExp(r'\bBleService\s*\(');

  List<String> findMatchingDartFiles(String rootDir, RegExp pattern) {
    final dir = Directory(rootDir);
    if (!dir.existsSync()) return const [];

    final matched = <String>[];
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      if (pattern.hasMatch(content)) {
        matched.add(entity.path.replaceAll(r'\', '/'));
      }
    }
    matched.sort();
    return matched;
  }

  group('BLE architecture boundary', () {
    test('only lib/services/ble_service.dart may import universal_ble', () {
      final references = findMatchingDartFiles(
        'lib',
        universalBleImportPattern,
      );
      expect(references, [
        'lib/services/ble_service.dart',
      ], reason: 'universal_bleへの依存はlib/services/ble_service.dartに閉じ込めてください。');
    });

    test(
      'only test/services/ble_service_test.dart may import universal_ble',
      () {
        final references = findMatchingDartFiles(
          'test',
          universalBleImportPattern,
        );
        expect(references, [
          'test/services/ble_service_test.dart',
        ], reason: 'テストでもuniversal_bleの直接参照はble_service_test.dartのみに限定してください。');
      },
    );

    test(
      'only ble_service_provider.dart may import BleService directly in lib',
      () {
        final references = findMatchingDartFiles(
          'lib',
          bleServiceImportPattern,
        );
        expect(
          references,
          ['lib/providers/ble/di/ble_service_provider.dart'],
          reason: 'BleServiceの直接importはDI（lib/providers/ble/di/ble_service_provider.dart）のみ許可します。',
        );
      },
    );

    test(
      'only ble_service_provider.dart may instantiate BleService in lib',
      () {
        final references = findMatchingDartFiles(
          'lib',
          bleServiceInstantiationPattern,
        );
        expect(references, [
          'lib/providers/ble/di/ble_service_provider.dart',
        ], reason: 'BleServiceは直接生成せずbleServiceProvider経由でDIしてください。');
      },
    );
  });
}
