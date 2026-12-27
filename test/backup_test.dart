import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_horarios/services/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart' as mobile;

class TestPicker extends FilePicker {
  String? destination;
  Uint8List? receivedBytes;
  @override
  Future<String?> saveFile(
      {String? dialogTitle,
      String? fileName,
      String? initialDirectory,
      FileType type = FileType.any,
      List<String>? allowedExtensions,
      Uint8List? bytes,
      bool lockParentWindow = false}) async {
    receivedBytes = bytes;
    return destination;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  mobile.databaseFactory = databaseFactoryFfi;
  late Directory directory;
  late DatabaseHelper helper;
  late TestPicker picker;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('horarios_backup_');
    final db = await openDatabase('${directory.path}/gestao_horarios.db',
        version: 3, onCreate: (db, _) async {
      await db.execute(
          'CREATE TABLE perfil(id INTEGER, nomeTrabalhador TEXT, salarioBase REAL, codigoPin TEXT, pinAtivo INTEGER)');
      await db.insert('perfil', {
        'id': 1,
        'nomeTrabalhador': 'Teste',
        'salarioBase': 1000,
        'codigoPin': 'PRIVATE_PIN_SENTINEL',
        'pinAtivo': 1
      });
      await db.execute(
          'CREATE TABLE registos(data TEXT, tipoDia TEXT, horasEfetivas REAL, horasContratadas REAL)');
      await db.insert('registos', {
        'data': '2026-10-16',
        'tipoDia': 'Trabalho',
        'horasEfetivas': 8,
        'horasContratadas': 8
      });
    });
    helper = DatabaseHelper.forTesting(db);
    picker = TestPicker();
    FilePicker.platform = picker;
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    await helper.fechar();
    await directory.delete(recursive: true);
  });
  test('Android export accepts a content URI without rewriting the file',
      () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    picker.destination = 'content://com.android.providers.documents/backup.db';
    expect(await helper.exportarEGuardarBaseDeDados(), isTrue);
    expect(picker.receivedBytes!.length, greaterThan(100));
  });
  test('desktop export writes the selected file', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    picker.destination = '${directory.path}/backup.db';
    expect(await helper.exportarEGuardarBaseDeDados(), isTrue);
    expect(
        (await DatabaseHelper.inspecionarCopia(picker.destination!)).lastDate,
        '2026-10-16');
    expect(picker.receivedBytes, isNull);
  });
  test('cancelling export creates no backup', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await helper.exportarEGuardarBaseDeDados(), isFalse);
  });
  test(
      'snapshot preserves records but removes credentials and deleted PIN bytes',
      () async {
    final bytes = await helper.lerCopiaSeguranca();
    expect(
        String.fromCharCodes(bytes), isNot(contains('PRIVATE_PIN_SENTINEL')));
    final file =
        await File('${directory.path}/portable.db').writeAsBytes(bytes);
    final copy =
        await openDatabase(file.path, readOnly: true, singleInstance: false);
    expect((await copy.query('perfil')).single['codigoPin'], '');
    expect((await copy.query('perfil')).single['pinAtivo'], 0);
    expect((await copy.query('registos')).single['data'], '2026-10-16');
    await copy.close();
    expect((await (await helper.database).query('perfil')).single['codigoPin'],
        'PRIVATE_PIN_SENTINEL');
  });
  test(
      'a pre-update checkpoint survives reopening without altering entered records',
      () async {
    final checkpoint = await helper.guardarAntesAtualizacao('1.0.8');
    final original = (await helper.database).path;
    await helper.fechar();
    final reopened = await openDatabase(original);
    expect((await reopened.query('registos')).single['data'], '2026-10-16');
    expect((await DatabaseHelper.inspecionarCopia(checkpoint)).lastDate,
        '2026-10-16');
    await reopened.close();
  });
}
