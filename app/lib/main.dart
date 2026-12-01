import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'caregiver_state.dart';
import 'cloud/cloud_models.dart';
import 'cloud/hestia_api.dart';
import 'screens/caregiver/alert_screen.dart';
import 'screens/caregiver/caregiver_home_screen.dart';
import 'screens/home_screen.dart';
import 'screens/role_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final api = defaultServerUrl.isEmpty ? null : HestiaApi(defaultServerUrl);
  runApp(HestiaApp(state: AppState(prefs, api: api)));
}

class HestiaApp extends StatefulWidget {
  const HestiaApp({super.key, required this.state});

  final AppState state;

  @override
  State<HestiaApp> createState() => _HestiaAppState();
}

class _HestiaAppState extends State<HestiaApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<CircleAlert> _alerts;

  @override
  void initState() {
    super.initState();
    // Notification touchée, ou alerte reçue application ouverte : l'alerte
    // s'affiche aussitôt, par-dessus l'écran en cours.
    _alerts = widget.state.caregiver.alertsToOpen.listen(_open);
  }

  void _open(CircleAlert alert) {
    final navigator = _navigator.currentState;
    if (navigator == null) {
      // Lancement de l'application : l'écran n'est pas encore prêt.
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(alert));
      return;
    }
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => AlertScreen(alert: alert)),
    );
  }

  @override
  void dispose() {
    _alerts.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: CaregiverScope(
        state: widget.state.caregiver,
        child: MaterialApp(
          title: 'Hestia',
          navigatorKey: _navigator,
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const _Root(),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return switch (state.role) {
      null => const RoleScreen(),
      Role.caregiver => const CaregiverHomeScreen(),
      Role.wearer =>
        state.isPaired ? const HomeScreen() : const WelcomeScreen(),
    };
  }
}
