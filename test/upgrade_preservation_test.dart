import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart' as mobile;
import 'package:gestao_horarios/services/database_helper.dart';
import 'package:gestao_horarios/services/auth_service.dart';
import 'package:gestao_horarios/services/device_lock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  mobile.databaseFactory = databaseFactoryFfi;
  test(
      'upgrading an existing database preserves all records, profile and legacy PIN',
      () async {
    final dir = await Directory.systemTemp.createTemp('horarios_upgrade_');
    await databaseFactory.setDatabasesPath(dir.path);
    FlutterSecureStorage.setMockInitialValues({});
    final old = await openDatabase('${dir.path}/gestao_horarios.db', version: 3,
        onCreate: (db, _) async {
      await db.execute(
          'CREATE TABLE perfil (id INTEGER PRIMARY KEY, nomeTrabalhador TEXT, nomeEmpresa TEXT, salarioBase REAL, valorSubsidioAlimentacao REAL, pinAtivo INTEGER, codigoPin TEXT, biometriaAtiva INTEGER)');
      await db.insert('perfil', {
        'id': 1,
        'nomeTrabalhador': 'Perfil existente',
        'nomeEmpresa': 'Empresa existente',
        'salarioBase': 1350,
        'valorSubsidioAlimentacao': 6,
        'pinAtivo': 1,
        'codigoPin': '4271',
        'biometriaAtiva': 0
      });
      await db.execute(
          'CREATE TABLE registos (id INTEGER PRIMARY KEY, data TEXT UNIQUE, tipoDia TEXT, horasEfetivas REAL, horasContratadas REAL)');
      for (final date in ['2026-09-07', '2026-09-20', '2026-10-16']) {
        await db.insert('registos', {
          'data': date,
          'tipoDia': 'Trabalho',
          'horasEfetivas': 8.5,
          'horasContratadas': 8
        });
      }
    });
    await old.close();
    try {
      final lock = await AuthService.estado();
      expect(lock.enabled, isTrue);
      expect(await DeviceLock.instance.verify('4271'), isTrue);
      final helper = DatabaseHelper.instance;
      expect((await helper.resumoAtual()).records, 3);
      expect((await helper.resumoAtual()).lastDate, '2026-10-16');
      final profile = await helper.getPerfil();
      expect(profile['nomeTrabalhador'], 'Perfil existente');
      expect(profile['salarioBase'], 1350);
      expect(profile['codigoPin'], '');
      final checkpoint = await helper.guardarAntesAtualizacao('1.0.9');
      await helper.fechar();
      expect((await AuthService.estado()).enabled, isTrue);
      expect(await DeviceLock.instance.verify('4271'), isTrue);
      expect((await helper.resumoAtual()).records, 3);
      expect((await DatabaseHelper.inspecionarCopia(checkpoint)).records, 3);
    } finally {
      await DatabaseHelper.instance.fechar();
      await dir.delete(recursive: true);
    }
  });
}
