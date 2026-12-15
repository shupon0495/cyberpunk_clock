import 'package:cyberpunk_clock/clock_display_schedule.dart';
import 'package:material_ui/material_ui.dart';

class ClockPage extends StatefulWidget {
  const ClockPage({super.key});

  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> {
  Future<void> _addDisplayItem() async {
    final type = await showDialog<ClockDisplayType>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('表示する項目を追加'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final type in ClockDisplayType.values)
              ListTile(
                key: ValueKey('add-${type.name}'),
                leading: Icon(type.icon),
                title: Text(type.label),
                onTap: () => Navigator.of(context).pop(type),
              ),
          ],
        ),
      ),
    );
    if (!mounted || type == null) return;

    setState(() {
      clockDisplaySchedule.add([type.label, defaultDisplaySeconds]);
    });
  }

  void _changeDuration(int index, int change) {
    if (clockDisplaySchedule.length <= 1) return;
    final seconds = clockDisplaySchedule[index][1] as int;
    if (seconds + change < 1) return;

    setState(() {
      clockDisplaySchedule[index][1] = seconds + change;
    });
  }

  void _moveItem(int index, int direction) {
    final newIndex = index + direction;
    if (newIndex < 0 || newIndex >= clockDisplaySchedule.length) return;

    setState(() {
      final item = clockDisplaySchedule.removeAt(index);
      clockDisplaySchedule.insert(newIndex, item);
    });
  }

  void _removeItem(int index) {
    if (clockDisplaySchedule.length <= 1) return;
    setState(() => clockDisplaySchedule.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      key: const ValueKey('clock-page-scroll'),
      padding: const EdgeInsets.all(16),
      children: [
        _DeviceOverview(
          time: placeholderDeviceTime,
          batteryPercent: placeholderBatteryPercent,
          connectionStatus: placeholderConnectionStatus,
        ),
        const SizedBox(height: 24),
        Text('表示設定', style: textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
          '時計に表示する項目、順番、表示時間を設定します。',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('add-display-item'),
          onPressed: _addDisplayItem,
          icon: const Icon(Icons.add),
          label: const Text('項目を追加'),
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < clockDisplaySchedule.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ScheduleItemCard(
              key: ValueKey('display-item-$index'),
              index: index,
              itemName: clockDisplaySchedule[index][0] as String,
              displaySeconds: clockDisplaySchedule[index][1] as int,
              durationEnabled: clockDisplaySchedule.length > 1,
              canMoveUp: index > 0,
              canMoveDown: index < clockDisplaySchedule.length - 1,
              canDelete: clockDisplaySchedule.length > 1,
              onDecrease: () => _changeDuration(index, -1),
              onIncrease: () => _changeDuration(index, 1),
              onMoveUp: () => _moveItem(index, -1),
              onMoveDown: () => _moveItem(index, 1),
              onDelete: () => _removeItem(index),
            ),
          ),
      ],
    );
  }
}

class _DeviceOverview extends StatelessWidget {
  const _DeviceOverview({
    required this.time,
    required this.batteryPercent,
    required this.connectionStatus,
  });

  final String time;
  final int batteryPercent;
  final DeviceConnectionStatus connectionStatus;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('現在時刻', style: textTheme.titleMedium),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(time, style: textTheme.displaySmall),
                ),
                const SizedBox(height: 12),
                _ConnectionStatusBadge(status: connectionStatus),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox.square(
            dimension: 112,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: batteryPercent / 100,
                  strokeWidth: 8,
                  backgroundColor: colorScheme.primary.withValues(alpha: 0.16),
                  color: colorScheme.primary,
                ),
                Center(
                  child: Text(
                    '$batteryPercent%',
                    style: textTheme.titleLarge,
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

class _ConnectionStatusBadge extends StatelessWidget {
  const _ConnectionStatusBadge({required this.status});

  final DeviceConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final statusColor = status.colorFor(colorScheme);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(status.icon, size: 18, color: statusColor),
            const SizedBox(width: 6),
            Text(
              status.label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: statusColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleItemCard extends StatelessWidget {
  const _ScheduleItemCard({
    required this.index,
    required this.itemName,
    required this.displaySeconds,
    required this.durationEnabled,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.canDelete,
    required this.onDecrease,
    required this.onIncrease,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
    super.key,
  });

  final int index;
  final String itemName;
  final int displaySeconds;
  final bool durationEnabled;
  final bool canMoveUp;
  final bool canMoveDown;
  final bool canDelete;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;

  String get _preview => switch (itemName) {
    '時刻' => '表示例: $placeholderDeviceTime',
    '気温' =>
      '表示例: ${placeholderTemperatureCelsius.toStringAsFixed(1)} °C',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final durationColor = durationEnabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.38);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colorScheme.primaryContainer,
                  child: Text('${index + 1}', style: textTheme.labelLarge),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(itemName, style: textTheme.titleMedium),
                      Text(_preview, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('schedule-$index-move-up'),
                      tooltip: '上へ移動',
                      visualDensity: VisualDensity.compact,
                      onPressed: canMoveUp ? onMoveUp : null,
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      key: ValueKey('schedule-$index-move-down'),
                      tooltip: '下へ移動',
                      visualDensity: VisualDensity.compact,
                      onPressed: canMoveDown ? onMoveDown : null,
                      icon: const Icon(Icons.arrow_downward),
                    ),
                  ],
                ),
                IconButton(
                  key: ValueKey('schedule-$index-delete'),
                  tooltip: canDelete ? '項目を削除' : '最後の項目は削除できません',
                  onPressed: canDelete ? onDelete : null,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                Text(
                  '表示時間',
                  style: textTheme.bodyMedium?.copyWith(color: durationColor),
                ),
                const Spacer(),
                IconButton(
                  key: ValueKey('schedule-$index-decrease'),
                  tooltip: '表示時間を1秒減らす',
                  visualDensity: VisualDensity.compact,
                  onPressed: durationEnabled && displaySeconds > 1
                      ? onDecrease
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                Semantics(
                  label: '表示時間 $displaySeconds 秒',
                  child: Text(
                    '$displaySeconds 秒',
                    style: textTheme.titleSmall?.copyWith(color: durationColor),
                  ),
                ),
                IconButton(
                  key: ValueKey('schedule-$index-increase'),
                  tooltip: '表示時間を1秒増やす',
                  visualDensity: VisualDensity.compact,
                  onPressed: durationEnabled ? onIncrease : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
