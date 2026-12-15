import 'package:go_router/go_router.dart';

import '../modules/auth/views/login_screen.dart';
import '../modules/home/views/home_screen.dart';
import '../modules/settings/views/settings_screen.dart';
import 'app_routes.dart';

abstract final class AppPages {
  static final List<RouteBase> routes = [
    GoRoute(
      path: AppRoutes.pairing,
      name: AppRoutes.pairingName,
      builder: (context, state) => const PairingScreen(),
    ),
    GoRoute(
      path: AppRoutes.home,
      name: AppRoutes.homeName,
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: AppRoutes.settings,
      name: AppRoutes.settingsName,
      builder: (context, state) => const SettingsScreen(),
    ),
  ];
}
