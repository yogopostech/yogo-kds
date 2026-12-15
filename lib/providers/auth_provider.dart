import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yogo_kds/core/network/dio_client.dart';
import 'package:yogo_kds/data/repositories/pairing_repo.dart';
import '../core/storage/preferences.dart';


class AuthNotifier extends StateNotifier<bool> {
  // Initial state read from storage — already paired devices skip pairing
  AuthNotifier() : super(Preferences.isPaired);

  Future<PairingResult> pairDevice(String code) async {
    final result = await pairingRepository.pair(code);
    if (result.success) {
      state = true;
    }
    return result;
  }

  Future<void> logout() async {
    await Preferences.clearAuth();
    state = false;
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, bool>((ref) {
  final notifier = AuthNotifier();

  // Any API call that comes back 401 → log out (router then goes to /pairing)
  DioClient.onUnauthorized = notifier.logout;
  ref.onDispose(() => DioClient.onUnauthorized = null);

  return notifier;
});