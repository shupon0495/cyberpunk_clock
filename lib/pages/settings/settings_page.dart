import 'dart:async';

import 'package:cyberpunk_clock/models/theme/appearance.dart';
import 'package:cyberpunk_clock/providers/theme/state/theme_provider.dart';
import 'package:cyberpunk_clock/widgets/ble/ble_error_messages.dart';
import 'package:cyberpunk_clock/widgets/common/confirm_dialog.dart';
import 'package:cyberpunk_clock/widgets/common/responsive_content.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const List<Color> _presetColors = [
    Colors.deepPurple,
    Colors.cyan,
    Colors.pinkAccent,
    Colors.teal,
    Colors.amber,
    Colors.indigo,
    Colors.deepOrange,
    Colors.lightGreen,
  ];

  final TextEditingController _hexController = TextEditingController();
  bool _hexInitialized = false;
  String? _hexError;

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleResult(AppearanceUpdateResult result) async {
    if (!result.isSuccess && result.error != null) {
      _showSnackBar(appearanceErrorMessage(result.error!));
    }
  }

  Future<void> _onModeChanged(ThemeMode mode) async {
    final result = await ref
        .read(themeControllerProvider.notifier)
        .setMode(mode);
    await _handleResult(result);
  }

  Future<void> _onColorSelected(Color color) async {
    setState(() {
      _hexError = null;
      _hexController.text = Appearance.formatHexColor(color);
    });
    final result = await ref
        .read(themeControllerProvider.notifier)
        .setColor(color);
    await _handleResult(result);
  }

  Future<void> _onApplyHexColor() async {
    final parsed = Appearance.parseColor(_hexController.text);
    if (parsed == null) {
      setState(() {
        _hexError = '#RRGGBB 形式で入力してください（例: #00E5FF）';
      });
      return;
    }
    await _onColorSelected(parsed);
  }

  Future<void> _onFontChanged(AppearanceFont font) async {
    final result = await ref
        .read(themeControllerProvider.notifier)
        .setFont(font);
    await _handleResult(result);
  }

  Future<void> _onResetAppearance() async {
    final confirmed = await showConfirmDialog(
      context,
      title: '外観設定をリセットしますか？',
      message: 'テーマモード・アクセントカラー・フォントを初期状態に戻します。',
      confirmLabel: 'リセット',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final result = await ref.read(themeControllerProvider.notifier).reset();
    await _handleResult(result);
    if (result.isSuccess && mounted) {
      setState(() {
        _hexError = null;
        _hexController.text = const Appearance().hexColor;
      });
      _showSnackBar('外観設定を初期値に戻しました。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearanceAsync = ref.watch(themeControllerProvider);
    final appearance = appearanceAsync.asData?.value ?? const Appearance();
    final colorScheme = Theme.of(context).colorScheme;

    if (!_hexInitialized && appearanceAsync.hasValue) {
      _hexInitialized = true;
      _hexController.text = appearance.hexColor;
    }

    return ResponsiveContent(
      child: ListView(
        children: [
          Text(
            '外観設定',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'テーマモード',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('システム'),
                          icon: Icon(Icons.brightness_auto),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('ライト'),
                          icon: Icon(Icons.light_mode),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('ダーク'),
                          icon: Icon(Icons.dark_mode),
                        ),
                      ],
                      selected: {appearance.mode},
                      onSelectionChanged: (selected) {
                        unawaited(_onModeChanged(selected.first));
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'アクセントカラー',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final preset in _presetColors)
                        _ColorSwatchButton(
                          color: preset,
                          selected:
                              Appearance.normalizeColor(preset).toARGB32() ==
                              Appearance.normalizeColor(appearance.color)
                                  .toARGB32(),
                          onTap: () => unawaited(_onColorSelected(preset)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _hexController,
                          decoration: InputDecoration(
                            labelText: 'カスタムカラー (HEX)',
                            hintText: '#673AB7',
                            errorText: _hexError,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => unawaited(_onApplyHexColor()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: () => unawaited(_onApplyHexColor()),
                        child: const Text('適用'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'フォント',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<AppearanceFont>(
                    groupValue: appearance.font,
                    onChanged: (value) {
                      if (value != null) {
                        unawaited(_onFontChanged(value));
                      }
                    },
                    child: Column(
                      children: [
                        for (final font in AppearanceFont.values)
                          RadioListTile<AppearanceFont>(
                            contentPadding: EdgeInsets.zero,
                            value: font,
                            title: Text(
                              font.label,
                              style: TextStyle(fontFamily: font.family),
                            ),
                            subtitle: Text(
                              'KEIKO 12:34:56',
                              style: TextStyle(fontFamily: font.family),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(Icons.wallpaper, color: colorScheme.primary),
              title: const Text('壁紙'),
              subtitle: const Text('今後のアップデートで対応予定です'),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => unawaited(_onResetAppearance()),
              icon: const Icon(Icons.restore),
              label: const Text('外観設定をリセット'),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'アプリ情報',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('KEIKO'),
                  subtitle: Text('Bluetooth 時計管理アプリ'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('オープンソースライセンス'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'KEIKO',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const new({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? colorScheme.onSurface : colorScheme.outline,
            width: selected ? 3 : 1,
          ),
        ),
        child: selected
            ? const Icon(Icons.check, size: 18, color: Colors.white)
            : null,
      ),
    );
  }
}
