import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gestao_horarios/services/device_lock.dart';
import 'package:gestao_horarios/services/update_service.dart';

class MemoryLockStore implements LockStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

Map<String, dynamic> release() => {
      'tag_name': 'v1.0.8',
      'draft': false,
      'prerelease': false,
      'assets': [
        {
          'name': 'app-release.apk',
          'state': 'uploaded',
          'size': 62000000,
          'digest': 'sha256:${List.filled(64, 'a').join()}',
          'browser_download_url':
              'https://github.com/ruialves93/Gestao_Horarios/releases/download/v1.0.8/app-release.apk'
        }
      ]
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('official stable update metadata is accepted with a strong digest', () {
    expect(ReleaseAsset.fromJson(release()).version, '1.0.8');
  });
  test('GitHub metadata cannot redirect users to another repository or host',
      () {
    for (final url in [
      'https://evil.example/app.apk',
      'https://github.com/another/repo/releases/download/v1.0.8/app-release.apk',
      'http://github.com/ruialves93/Gestao_Horarios/releases/download/v1.0.8/app-release.apk'
    ]) {
      final data = release();
      (data['assets'] as List).single['browser_download_url'] = url;
      expect(() => ReleaseAsset.fromJson(data), throwsFormatException);
    }
  });
  test(
      'missing digests, duplicate APKs, oversized files and drafts are rejected',
      () {
    final missing = release();
    (missing['assets'] as List).single.remove('digest');
    final duplicate = release();
    (duplicate['assets'] as List)
        .add(Map<String, Object>.from((duplicate['assets'] as List).first));
    final large = release();
    (large['assets'] as List).single['size'] = 999999999;
    final draft = release()..['draft'] = true;
    for (final data in [missing, duplicate, large, draft]) {
      expect(() => ReleaseAsset.fromJson(data), throwsA(anything));
    }
  });
  test('updater never offers a downgrade and refuses oversized responses',
      () async {
    final client =
        MockClient((_) async => http.Response(jsonEncode(release()), 200));
    expect(await UpdateService.procurarAtualizacao('1.0.9', client: client),
        isNull);
    final large = MockClient(
        (_) async => http.Response(List.filled(300000, 'a').join(), 200));
    await expectLater(UpdateService.procurarAtualizacao('1.0.7', client: large),
        throwsFormatException);
    client.close();
    large.close();
  });
  test(
      'semantic comparison does not merge prerelease and build digits into versions',
      () {
    expect(AppVersion.parse('1.0.10').compareTo(AppVersion.parse('1.0.9')),
        greaterThan(0));
    for (final version in ['1.0.9-rc1', '1.0.9+10', '1.x.9', '../1.0.9']) {
      expect(() => AppVersion.parse(version), throwsFormatException);
    }
  });
  test(
      'legacy PIN migration survives restart and never persists a plaintext PIN',
      () async {
    final storage = MemoryLockStore();
    final lock = DeviceLock(store: storage);
    await lock.migrateLegacy(
        {'pinAtivo': 1, 'codigoPin': '4271', 'biometriaAtiva': 0});
    expect((jsonDecode(storage.value!) as Map).values, isNot(contains('4271')));
    final reopened = DeviceLock(store: storage);
    expect((await reopened.status()).enabled, isTrue);
    expect(await reopened.verify('4271'), isTrue);
    await reopened.migrateLegacy({'pinAtivo': 0});
    expect((await reopened.status()).enabled, isTrue);
  });
  test('PIN attempt limits persist and a corrupted lock fails closed',
      () async {
    final storage = MemoryLockStore();
    var now = DateTime.utc(2026, 10, 18);
    final lock = DeviceLock(store: storage, now: () => now);
    await lock.migrateLegacy({'pinAtivo': 0});
    await lock.configure(enabled: true, biometric: false, newPin: '987654');
    for (var i = 0; i < 5; i++) {
      expect(await lock.verify('000000'), isFalse);
    }
    final reopened = DeviceLock(store: storage, now: () => now);
    expect(await reopened.verify('987654'), isFalse);
    now = now.add(const Duration(seconds: 31));
    expect(await reopened.verify('987654'), isTrue);
    storage.value = '{invalid';
    await expectLater(reopened.status(), throwsA(anything));
  });
}
