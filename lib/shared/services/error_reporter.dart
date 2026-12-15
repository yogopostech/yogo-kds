import 'package:flutter/foundation.dart';

class ErrorReporter {
  static Future<void> report(Object error, [StackTrace? stack]) async {
    debugPrint('[ERROR] $error');
    if (stack != null) debugPrint(stack.toString());
  }
}
