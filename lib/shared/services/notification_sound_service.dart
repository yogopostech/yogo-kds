

import 'package:audioplayers/audioplayers.dart';

/// Plays the KDS notification sound (new order).
class NotificationSoundService {
  NotificationSoundService._();
  static final NotificationSoundService instance =
      NotificationSoundService._();

  final AudioPlayer _player = AudioPlayer();

  Future<void> playNewOrder() async {
    try {
      await _player.stop(); // no overlap
      await _player.play(AssetSource('sounds/notification_4.mp3'));
    } catch (_) {
      // a sound failure must not block the app
    }
  }
}