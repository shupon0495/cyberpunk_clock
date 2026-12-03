import 'package:cyberpunk_clock/clock_bluetooth.dart';
import 'package:cyberpunk_clock/routing/router.dart';
import 'package:cyberpunk_clock/settings/appearance.dart';
import 'package:cyberpunk_clock/settings/appearance_page.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(MyApp(preferences: preferences));
}

class MyApp extends StatefulWidget {
  const new({this.preferences, super.key});

  final SharedPreferences? preferences;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final ValueNotifier<Appearance> _appearance = ValueNotifier(
    Appearance.load(widget.preferences),
  );
  late final _bluetooth = ClockBluetooth(widget.preferences);
  late final GoRouter _router = createRouter(
    (context) => AppearancePage(appearance: _appearance, onChanged: _update),
    _bluetooth,
  );
  Future<void> _pendingSave = Future.value();

  Future<void> _update(Appearance appearance) async {
    _appearance.value = appearance;
    final preferences = widget.preferences;
    if (preferences == null) return;

    _pendingSave = _pendingSave.then((_) async {
      try {
        if (await appearance.save(preferences)) return;
      } on Exception catch (error) {
        debugPrint('Could not save appearance settings: $error');
      }
      if (mounted) {
        _messenger.currentState?.showSnackBar(
          const SnackBar(content: Text('Could not save appearance settings.')),
        );
      }
    });
    await _pendingSave;
  }

  @override
  void dispose() {
    _router.dispose();
    _bluetooth.dispose();
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _appearance,
      builder: (context, appearance, child) {
        return MaterialApp.router(
          title: 'Cyberpunk Clock',
          scaffoldMessengerKey: _messenger,
          theme: appearance.theme(Brightness.light),
          darkTheme: appearance.theme(Brightness.dark),
          themeMode: appearance.mode,
          routerConfig: _router,
        );
      },
    );
  }
}
