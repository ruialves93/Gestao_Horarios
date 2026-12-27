import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'backup_store.dart';
import 'database_helper.dart';

class AppVersion implements Comparable<AppVersion> {
  AppVersion(this.parts);
  final List<int> parts;
  static AppVersion parse(String value) {
    if (!RegExp(r'^\d{1,6}\.\d{1,6}\.\d{1,6}$').hasMatch(value)) {
      throw const FormatException('Versão de atualização inválida.');
    }
    return AppVersion(value.split('.').map(int.parse).toList());
  }

  @override
  int compareTo(AppVersion other) {
    for (var i = 0; i < 3; i++) {
      final result = parts[i].compareTo(other.parts[i]);
      if (result != 0) return result;
    }
    return 0;
  }
}

class ReleaseAsset {
  const ReleaseAsset(this.version, this.url, this.sha256, this.size);
  final String version;
  final String url;
  final String sha256;
  final int size;
  static const repository = 'ruialves93/Gestao_Horarios';
  static ReleaseAsset fromJson(Map<String, dynamic> data) {
    if (data['draft'] != false || data['prerelease'] != false) {
      throw const FormatException(
          'A versão não está pronta para distribuição.');
    }
    final tag = data['tag_name'];
    if (tag is! String || !tag.startsWith('v')) {
      throw const FormatException('Etiqueta de versão inválida.');
    }
    final version = tag.substring(1);
    AppVersion.parse(version);
    final files = (data['assets'] as List)
        .where((file) => file is Map && file['name'] == 'app-release.apk')
        .toList();
    if (files.length != 1) {
      throw const FormatException('O APK oficial não está disponível.');
    }
    final file = files.single as Map;
    final expectedUrl =
        'https://github.com/$repository/releases/download/v$version/app-release.apk';
    final digest = file['digest'];
    final size = file['size'];
    if (file['state'] != 'uploaded' ||
        file['browser_download_url'] != expectedUrl ||
        digest is! String ||
        !RegExp(r'^sha256:[a-f0-9]{64}$').hasMatch(digest) ||
        size is! int ||
        size <= 0 ||
        size > 150 * 1024 * 1024) {
      throw const FormatException(
          'A origem ou integridade da atualização não pôde ser validada.');
    }
    return ReleaseAsset(version, expectedUrl, digest.substring(7), size);
  }
}

class UpdateService {
  static const _channel = MethodChannel('gestao_horarios/secure_updates');
  static bool _checking = false;

  static Future<ReleaseAsset?> procurarAtualizacao(String installed,
      {http.Client? client}) async {
    final owned = client == null;
    final connection = client ?? http.Client();
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    try {
      final request = http.Request(
          'GET',
          Uri.parse(
              'https://api.github.com/repos/${ReleaseAsset.repository}/releases/latest'))
        ..followRedirects = false
        ..headers['Accept'] = 'application/vnd.github+json';
      final response =
          await connection.send(request).timeout(const Duration(seconds: 12));
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw const FormatException(
            'Não foi possível consultar a atualização oficial.');
      }
      final bytes = <int>[];
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 12))) {
        if (DateTime.now().isAfter(deadline)) {
          throw const FormatException(
              'A consulta de atualização excedeu o tempo permitido.');
        }
        if (bytes.length + chunk.length > 256 * 1024) {
          throw const FormatException(
              'A resposta de atualização excede o limite permitido.');
        }
        bytes.addAll(chunk);
      }
      final release = ReleaseAsset.fromJson(
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
      return AppVersion.parse(release.version)
                  .compareTo(AppVersion.parse(installed)) >
              0
          ? release
          : null;
    } finally {
      if (owned) connection.close();
    }
  }

  static Future<void> verificarEForcarAtualizacao(BuildContext context,
      {bool manual = false, Function(String)? onFeedback}) async {
    if (_checking) return;
    _checking = true;
    try {
      final installed = await PackageInfo.fromPlatform();
      final release = await procurarAtualizacao(installed.version);
      if (!context.mounted) return;
      if (release == null) {
        if (manual) onFeedback?.call('A aplicação está atualizada.');
        return;
      }
      bool busy = false;
      String? message;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, update) => PopScope(
                canPop: !busy,
                child: AlertDialog(
                  title: const Text('Atualização disponível'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Versão ${release.version}'),
                    const SizedBox(height: 12),
                    const Text(
                        'O ficheiro será verificado antes de abrir o instalador. Os dados da aplicação serão mantidos.'),
                    if (busy)
                      const Padding(
                          padding: EdgeInsets.all(16),
                          child: CircularProgressIndicator()),
                    if (message != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(message!)),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: busy ? null : () => Navigator.pop(ctx),
                        child: const Text('Mais tarde')),
                    FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                if (kIsWeb ||
                                    defaultTargetPlatform !=
                                        TargetPlatform.android) {
                                  update(() => message =
                                      'A instalação verificada está disponível no Android.');
                                  return;
                                }
                                update(() {
                                  busy = true;
                                  message = null;
                                });
                                try {
                                  await BackupStore.instance
                                      .locked((_, __) async {
                                    await DatabaseHelper.instance
                                        .guardarAntesAtualizacao(
                                            release.version);
                                  });
                                  final result = await _channel
                                      .invokeMethod<String>(
                                          'downloadAndInstall', {
                                    'version': release.version,
                                    'url': release.url,
                                    'sha256': release.sha256,
                                    'size': release.size,
                                  });
                                  if (!ctx.mounted) return;
                                  if (result == 'installer_opened') {
                                    Navigator.pop(ctx);
                                  } else {
                                    update(() => message =
                                        'Autorize esta aplicação no ecrã do Android e volte a tocar em Atualizar.');
                                  }
                                } on PlatformException catch (e) {
                                  if (ctx.mounted) {
                                    update(() => message = e.message ??
                                        'A atualização foi recusada.');
                                  }
                                } catch (_) {
                                  if (ctx.mounted) {
                                    update(() => message =
                                        'Não foi possível preparar uma atualização segura. Nenhum dado foi apagado.');
                                  }
                                } finally {
                                  if (ctx.mounted) update(() => busy = false);
                                }
                              },
                        child: const Text('Atualizar')),
                  ],
                ))),
      );
    } catch (_) {
      if (manual) {
        onFeedback?.call(
            'Não foi possível verificar uma atualização segura. Tente novamente mais tarde.');
      }
    } finally {
      _checking = false;
    }
  }
}
