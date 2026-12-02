import 'package:crypto/crypto.dart';
import '../../../services/http/app_http.dart';

class DonnyLicenseDenied implements Exception {
  const DonnyLicenseDenied();
  @override
  String toString() => 'Licence překladu nebyla ověřena';
}

/// Public gateway; credentials remain on the server.
class DonnyBuildClient {
  static const _base = 'https://donny-build-api.luciferbelzebob.workers.dev';
  static Future<List<int>> fetch(Map<String, dynamic> identity, {
    required String? api, required String? target,
    required void Function() onBuild,
    required bool Function() isCancelled,
  }) async {
    if (api == null || target != 'f7') throw StateError('Neznámé SDK Flipperu');
    void check() {
      if (isCancelled()) throw StateError('Instalace zrušena');
    }
    check();
    onBuild();
    final dynamic submitted;
    try {
      submitted = await AppHttp.postJson(Uri.parse('$_base/v1/jobs'), {
        'id': identity['id'], 'repository': identity['repository'],
        'revision': identity['revision'], 'subdir': identity['subdir'] ?? '.',
      });
    } on AppHttpException catch (e) {
      if (e.statusCode == 403 && (e.body?.contains('license_not_verified') ?? false)) throw const DonnyLicenseDenied();
      rethrow;
    }
    final id = submitted is Map ? submitted['id'] : null;
    if (id is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) {
      throw StateError('Neplatná odpověď build serveru');
    }
    final deadline = DateTime.now().add(const Duration(hours: 4));
    while (DateTime.now().isBefore(deadline)) {
      check();
      final job = await AppHttp.getJson(Uri.parse('$_base/v1/jobs/$id'));
      if (job is! Map) throw StateError('Neplatný stav úlohy');
      switch (job['state']) {
        case 'ready':
          if (job['api_version'] != api || job['target'] != target) {
            throw StateError('Nekompatibilní SDK sestavené aplikace');
          }
          final url = Uri.tryParse(job['download_url']?.toString() ?? '');
          final hash = job['sha256'];
          if (url == null || url.scheme != 'https' || url.host != 'github.com' ||
              !url.path.startsWith('/luciferbelzebob3-afk/DONNYBOYCZ-BUILD-SERVER/releases/download/') ||
              !url.path.endsWith('.fap') || hash is! String ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
            throw StateError('Neplatný výstup build serveru');
          }
          final bytes = await AppHttp.getBytes(url);
          check();
          if (sha256.convert(bytes).toString() != hash) {
            throw StateError('Kontrolní součet FAP nesouhlasí');
          }
          return bytes;
        case 'publication_blocked':
          throw StateError('Publikace české aplikace nebyla schválena');
        case 'failed':
          throw StateError('Překlad nebo sestavení selhalo');
        case 'queued':
        case 'dispatch_unknown':
        case 'preparing':
        case 'translating':
        case 'compiling':
        case 'validating':
        case 'awaiting_publication':
          break;
        default:
          throw StateError('Neznámý stav build serveru');
      }
      await Future<void>.delayed(const Duration(seconds: 15));
    }
    throw StateError('Časový limit build serveru');
  }
}
