import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

const _batteryLevel = 0.82;

class ClockPage extends StatefulWidget {
  const ClockPage({super.key});

  @override
  State<ClockPage> createState() => _ClockPageState();
}

class _ClockPageState extends State<ClockPage> {
  DateTime _now = DateTime.now();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = DateTime.now();
      if (_now.hour != now.hour || _now.minute != now.minute) {
        setState(() => _now = now);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final time =
        '${_now.hour.toString().padLeft(2, '0')}:'
        '${_now.minute.toString().padLeft(2, '0')}';

    return LayoutBuilder(
      builder: (context, constraints) {
        final diameter = math
            .min(constraints.biggest.shortestSide * 0.82, 380.0)
            .toDouble();

        return Center(
          child: SizedBox.square(
            dimension: diameter,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: CircularProgressIndicator(
                    value: _batteryLevel,
                    strokeWidth: 10,
                    strokeCap: StrokeCap.round,
                    backgroundColor: colorScheme.primary.withValues(
                      alpha: 0.16,
                    ),
                    color: colorScheme.primary,
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      time,
                      style: Theme.of(context).textTheme.displayLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${(_batteryLevel * 100).round()}%',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'BATTERY',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
