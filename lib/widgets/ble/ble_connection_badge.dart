import 'package:material_ui/material_ui.dart';

enum BleBadgeStatus { connected, connecting, disconnecting, disconnected }

class BleConnectionBadge extends StatelessWidget {
  const new({required this.status, super.key});

  final BleBadgeStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (label, bg, fg, icon) = switch (status) {
      BleBadgeStatus.connected => (
        '接続中',
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
        Icons.bluetooth_connected,
      ),
      BleBadgeStatus.connecting => (
        '接続処理中',
        colorScheme.secondaryContainer,
        colorScheme.onSecondaryContainer,
        Icons.sync,
      ),
      BleBadgeStatus.disconnecting => (
        '切断中',
        colorScheme.secondaryContainer,
        colorScheme.onSecondaryContainer,
        Icons.sync,
      ),
      BleBadgeStatus.disconnected => (
        '未接続',
        colorScheme.surfaceContainerHighest,
        colorScheme.onSurfaceVariant,
        Icons.bluetooth_disabled,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: fg, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
