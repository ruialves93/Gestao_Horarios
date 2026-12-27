import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class LockStore {
  Future<String?> read();
  Future<void> write(String value);
}

class SecureLockStore implements LockStore {
  static const _storage =
      FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  static const _key = 'gestao_device_lock_v1';
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
}

class LockStatus {
  const LockStatus(this.enabled, this.biometric, this.lockedUntil);
  final bool enabled;
  final bool biometric;
  final DateTime? lockedUntil;
}

/// Device credentials are deliberately separate from the portable SQLite data.
class DeviceLock {
  DeviceLock({LockStore? store, DateTime Function()? now})
      : _store = store ?? SecureLockStore(),
        _now = now ?? DateTime.now;
  static final instance = DeviceLock();
  final LockStore _store;
  final DateTime Function() _now;
  final _algorithm =
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);
  Future<Map<String, dynamic>?> _read() async {
    final value = await _store.read();
    if (value == null) return null;
    final data = jsonDecode(value) as Map<String, dynamic>;
    if (data['schema'] != 1 ||
        data['enabled'] is! bool ||
        (data['enabled'] == true &&
            (data['hash'] is! String || data['salt'] is! String))) {
      throw StateError('A configuração de segurança não pôde ser validada.');
    }
    return data;
  }

  Future<void> _write(Map<String, dynamic> data) =>
      _store.write(jsonEncode(data));
  Future<Map<String, dynamic>> _record(String pin, bool biometric) async {
    final rng = Random.secure();
    final salt = List<int>.generate(24, (_) => rng.nextInt(256));
    final derived = await _algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    return {
      'schema': 1,
      'enabled': true,
      'biometric': biometric,
      'salt': base64Encode(salt),
      'hash': base64Encode(await derived.extractBytes()),
      'failures': 0
    };
  }

  Future<void> migrateLegacy(Map<String, dynamic> profile) async {
    if (await _read() != null) return;
    if (profile['pinAtivo'] == 1) {
      final pin = profile['codigoPin']?.toString() ?? '';
      if (pin.isEmpty || pin.length > 64) {
        throw StateError('O PIN anterior não pôde ser migrado.');
      }
      await _write(await _record(pin, profile['biometriaAtiva'] == 1));
    } else {
      await _write(
          {'schema': 1, 'enabled': false, 'biometric': false, 'failures': 0});
    }
  }

  Future<LockStatus> status() async {
    final data = await _read();
    if (data == null) {
      throw StateError('A segurança ainda não foi inicializada.');
    }
    return LockStatus(data['enabled'] == true, data['biometric'] == true,
        DateTime.tryParse(data['lockedUntil']?.toString() ?? ''));
  }

  Future<bool> verify(String pin) async {
    final data = await _read();
    if (data == null || data['enabled'] != true) return false;
    final until = DateTime.tryParse(data['lockedUntil']?.toString() ?? '');
    if (until != null && until.isAfter(_now().toUtc())) return false;
    final derived = await _algorithm.deriveKey(
        secretKey: SecretKey(utf8.encode(pin)),
        nonce: base64Decode(data['salt'] as String));
    final valid = SecretKeyData(await derived.extractBytes()) ==
        SecretKeyData(base64Decode(data['hash'] as String));
    if (valid) {
      data['failures'] = 0;
      data.remove('lockedUntil');
    } else {
      final failures = (data['failures'] as int? ?? 0) + 1;
      data['failures'] = failures;
      if (failures >= 5) {
        final seconds = failures >= 15
            ? 3600
            : failures >= 10
                ? 300
                : 30;
        data['lockedUntil'] =
            _now().toUtc().add(Duration(seconds: seconds)).toIso8601String();
      }
    }
    await _write(data);
    return valid;
  }

  Future<void> configure(
      {required bool enabled, required bool biometric, String? newPin}) async {
    final current = await _read();
    if (!enabled) {
      await _write(
          {'schema': 1, 'enabled': false, 'biometric': false, 'failures': 0});
    } else if (newPin?.isNotEmpty == true) {
      if (!RegExp(r'^\d{6,12}$').hasMatch(newPin!)) {
        throw const FormatException(
            'O novo PIN deve ter entre 6 e 12 dígitos.');
      }
      await _write(await _record(newPin, biometric));
    } else {
      if (current?['enabled'] != true) {
        throw const FormatException('Defina um PIN de 6 a 12 dígitos.');
      }
      current!['biometric'] = biometric;
      await _write(current);
    }
  }
}
