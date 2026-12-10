import 'package:flutter/foundation.dart';

/// Central error reporting. There is no crash-reporting service yet, so it
/// only writes a debug log. Plug Sentry / Crashlytics in here when needed.
class ErrorReporter {
  static Future<void> report(Object error, [StackTrace? stack]) async {
    debugPrint('[ERROR] $error');
    if (stack != null) debugPrint(stack.toString());
  }
}
