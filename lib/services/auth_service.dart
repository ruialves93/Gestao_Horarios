import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'device_lock.dart';
import 'database_helper.dart';

class AuthService {
  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<LockStatus> estado() async {
    final profile = await DatabaseHelper.instance.getPerfil();
    await DeviceLock.instance.migrateLegacy(profile);
    await DatabaseHelper.instance.limparCredenciaisLegadas();
    return DeviceLock.instance.status();
  }

  static Future<bool> dispoeBiometria() async {
    try {
      final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await _auth.isDeviceSupported();
      return canAuthenticate;
    } on PlatformException catch (_) {
      return false;
    }
  }

  static Future<bool> autenticarComBiometria() async {
    try {
      return await _auth.authenticate(
        localizedReason:
            'Por favor, confirme a sua impressão digital para desbloquear a aplicação.',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } on PlatformException catch (_) {
      return false;
    }
  }
}
