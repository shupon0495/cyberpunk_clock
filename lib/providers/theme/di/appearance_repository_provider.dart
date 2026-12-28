import 'package:cyberpunk_clock/providers/di/shared_preferences_provider.dart';
import 'package:cyberpunk_clock/repositories/theme/appearance_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'appearance_repository_provider.g.dart';

@Riverpod(keepAlive: true)
AppearanceRepository appearanceRepository(Ref ref) {
  final preferences = ref.watch(sharedPreferencesProvider);
  return AppearanceRepository(preferences);
}
