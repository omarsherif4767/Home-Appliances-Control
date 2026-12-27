import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'art.dart';
import 'board_controller.dart';
import 'motion.dart';
import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'storage.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = BoardController(PrefsStorage());
  controller.load(); // saved limit and door log
  runApp(HomeAppliancesApp(controller: controller));
}

/// The app: shows the connect screen until a board is connected, then the
/// home screen. It also shows every alert from the controller, whatever
/// screen is open.
class HomeAppliancesApp extends StatefulWidget {
  const HomeAppliancesApp({super.key, required this.controller});

  final BoardController controller;

  @override
  State<HomeAppliancesApp> createState() => _HomeAppliancesAppState();
}

class _HomeAppliancesAppState extends State<HomeAppliancesApp> {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _navigator = GlobalKey<NavigatorState>();
  StreamSubscription<AppAlert>? _alerts;
  bool _alarmDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _alerts = widget.controller.alerts.listen(_showAlert);
  }

  @override
  void dispose() {
    _alerts?.cancel();
    super.dispose();
  }

  void _showAlert(AppAlert alert) {
    if (alert.isTemperature) {
      _showTemperatureAlarm(alert.message);
    } else {
      if (alert.isVibration) HapticFeedback.vibrate();
      // The newest message replaces the old one, so they never queue up.
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(alert.message)));
    }
  }

  /// The temperature alert: vibrate and show a pop-up (only one at a time).
  void _showTemperatureAlarm(String message) {
    final context = _navigator.currentContext;
    if (context == null || _alarmDialogOpen) return;
    HapticFeedback.vibrate();
    _alarmDialogOpen = true;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Float(
          height: 5,
          seconds: 1.4,
          turn: 0.06,
          child: ArtImage(Art.fire, size: 72),
        ),
        title: const Text('Temperature alert'),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    ).whenComplete(() => _alarmDialogOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return MaterialApp(
      title: 'Home Appliances',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messenger,
      navigatorKey: _navigator,
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      home: ListenableBuilder(
        listenable: controller,
        // A soft fade and zoom when the board connects or disconnects.
        builder: (context, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.96, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: controller.isConnected
              ? HomeScreen(
                  key: const ValueKey('home'),
                  controller: controller,
                )
              : ConnectScreen(
                  key: const ValueKey('connect'),
                  controller: controller,
                ),
        ),
      ),
    );
  }
}
