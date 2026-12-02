import 'package:cyberpunk_clock/settings/appearance.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
                const SizedBox(height: 24),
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
                  subtitle: Text(settings.hexColor),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () async {
                    final color = await showDialog<Color>(
                      context: context,
                      builder: (context) =>
                          _ColorDialog(hexColor: settings.hexColor),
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
  const new({required this.hexColor});

  final String hexColor;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  final _form = GlobalKey<FormState>();
  late String _input = widget.hexColor;

  void _apply() {
    if (_form.currentState!.validate()) {
      Navigator.of(context).pop(Appearance.parseColor(_input));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Accent color'),
      scrollable: true,
      content: Form(
        key: _form,
        child: TextFormField(
          initialValue: widget.hexColor,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Hex color',
            hintText: '#00BCD4',
          ),
          textInputAction: TextInputAction.done,
          onChanged: (value) => _input = value,
          onFieldSubmitted: (_) => _apply(),
          validator: (value) => Appearance.parseColor(value ?? '') == null
              ? 'Enter a 6-digit hex color.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _apply, child: const Text('Apply')),
      ],
    );
  }
}
