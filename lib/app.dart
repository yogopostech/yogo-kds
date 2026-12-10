import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:yogo_kds/routes/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'providers/theme_provider.dart';

void main() {
  runApp(
    const ProviderScope(
      child: App(),
    ),
  );
}

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'YOGO KDS',
      debugShowCheckedModeBanner: false,
       scrollBehavior: const MaterialScrollBehavior().copyWith(
    dragDevices: {
      PointerDeviceKind.touch,
      PointerDeviceKind.mouse,      // ← mouse drag scroll/swipe
      PointerDeviceKind.trackpad,
      PointerDeviceKind.stylus,
    },
  ),

      // ✅ Light theme — Poppins
      theme: AppTheme.light.copyWith(
        textTheme: GoogleFonts.poppinsTextTheme(AppTheme.light.textTheme),
      ),

      // ✅ Dark theme — Poppins
      darkTheme: AppTheme.dark.copyWith(
        textTheme: GoogleFonts.poppinsTextTheme(AppTheme.dark.textTheme),
      ),

      themeMode: themeMode,
      routerConfig: router,
    );
  }
}