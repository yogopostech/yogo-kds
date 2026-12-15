import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/auth_provider.dart';
import 'app_pages.dart';
import 'app_routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.home,
    routes: AppPages.routes,
    redirect: (context, state) => _authGuard(
      isPaired: ref.read(authProvider),
      location: state.matchedLocation,
    ),
  );

  ref.listen<bool>(authProvider, (_, __) => router.refresh());
  ref.onDispose(router.dispose);

  return router;
});

/// Unpaired devices may only see the pairing screen; paired devices skip it.
String? _authGuard({required bool isPaired, required String location}) {
  final isPairing = location == AppRoutes.pairing;

  if (!isPaired && !isPairing) return AppRoutes.pairing;
  if (isPaired && isPairing) return AppRoutes.home;
  return null;
}
