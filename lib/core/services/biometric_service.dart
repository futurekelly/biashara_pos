import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Biometric unlock (fingerprint / face) via the OS. An alternative way in
/// when a PIN is set — never a replacement for the PIN itself.
class BiometricService {
  final LocalAuthentication _auth = LocalAuthentication();

  /// False on devices without biometrics, and false (not a crash) when the
  /// platform channel is unavailable (e.g. in tests).
  Future<bool> get canCheck async {
    try {
      return await _auth.canCheckBiometrics &&
          await _auth.isDeviceSupported();
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
