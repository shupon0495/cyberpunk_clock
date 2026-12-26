import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class AppShell extends StatelessWidget {
  const new({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('KEIKO'),
        actions: [
          IconButton(
            icon: const Icon(Icons.devices),
            tooltip: 'Devices',
            onPressed: () => context.go('/device'),
          ),
        ],
      ),
      body: child,
    );
  }
}
