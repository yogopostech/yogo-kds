import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'core/storage/preferences.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Tablet-only KDS: lock to landscape, no rotation to portrait.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }
  // Init local storage (before runApp — crash-safe)
  await Preferences.init();
  Preferences.ensureStationId();

  // Generate a device id once and reuse it forever.
  if (Preferences.deviceId.isEmpty) {
    Preferences.deviceId = const Uuid().v4();
  }
  runApp(const ProviderScope(child: App()));
}
