import 'package:cyberpunk_clock/routing/router.dart';
import 'package:cyberpunk_clock/settings/appearance.dart';
import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

const _accentPalette = <int, String>{
  0xff673ab7: 'Deep purple',
  0xffe91e63: 'Pink',
  0xfff44336: 'Red',
  0xffff9800: 'Orange',
  0xff4caf50: 'Green',
  0xff009688: 'Teal',
  0xff00bcd4: 'Cyan',
  0xff2196f3: 'Blue',
  0xff607d8b: 'Blue grey',
};

class AppearancePage extends StatelessWidget {
  const new({required this.appearance, required this.onChanged, super.key});

  final ValueListenable<Appearance> appearance;
  final ValueChanged<Appearance> onChanged;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ValueListenableBuilder(
          valueListenable: appearance,
          builder: (context, settings, child) {
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Settings',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bluetooth),
                  title: const Text('Bluetooth connection'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go(bluetoothSettingsPath),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<ThemeMode>(
                  initialValue: settings.mode,
                  decoration: const InputDecoration(
                    labelText: 'Theme',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('Follow system'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Light'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Dark'),
                    ),
                  ],
                  onChanged: (mode) =>
                      onChanged(appearance.value.copyWith(mode: mode)),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.circle, color: settings.color),
                  title: const Text('Accent color'),
                  subtitle: Text(
                    _accentPalette[settings.color.toARGB32()] ?? 'Custom color',
                  ),
                  trailing: const Icon(Icons.palette_outlined),
                  onTap: () async {
                    final color = await showDialog<Color>(
                      context: context,
                      builder: (context) => _ColorDialog(color: settings.color),
                    );
                    if (context.mounted && color != null) {
                      onChanged(appearance.value.copyWith(color: color));
                    }
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<AppearanceFont>(
                  initialValue: settings.font,
                  decoration: const InputDecoration(
                    labelText: 'Font',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final font in AppearanceFont.values)
                      DropdownMenuItem(value: font, child: Text(font.label)),
                  ],
                  onChanged: (font) =>
                      onChanged(appearance.value.copyWith(font: font)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const new({required this.color});

  final Color color;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late final int _initialColor = widget.color.toARGB32();
  late int _selectedColor = _initialColor;

  @override
  Widget build(BuildContext context) {
    final choices = {
      if (!_accentPalette.containsKey(_initialColor))
        _initialColor: 'Custom color',
      ..._accentPalette,
    };

    return AlertDialog(
      title: const Text('Accent color'),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: color, value: label) in choices.entries)
              ChoiceChip(
                avatar: Icon(Icons.circle, color: Color(color), size: 16),
                label: Text(label),
                selected: _selectedColor == color,
                onSelected: (_) => setState(() => _selectedColor = color),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(Color(_selectedColor)),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
