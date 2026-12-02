import '../../../services/http/app_http.dart';

class DonnyReleaseIndex {
  static final _uri = Uri.parse('https://raw.githubusercontent.com/luciferbelzebob3-afk/DONNYBOYCZ-BUILD-SERVER/main/distribution/catalog.json');

  static Future<Map<String, dynamic>?> find(String alias, String? api, String? target) async {
    if (api == null || target != 'f7') return null;
    try {
      final body = await AppHttp.getJsonCached(_uri, ttl: const Duration(minutes: 5));
      if (body is! Map || body['applications'] is! List) return null;
      final matches = <Map<String, dynamic>>[];
      for (final row in body['applications']) {
        if (row is! Map<String, dynamic> || row['id'] != alias || row['api_version'] != api || row['target'] != target) continue;
        final url = row['download_url'];
        final hash = row['sha256'];
        if (url is! String || hash is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) continue;
        final u = Uri.tryParse(url);
        if (u == null || u.scheme != 'https' || u.host != 'github.com' || !u.path.startsWith('/luciferbelzebob3-afk/DONNYBOYCZ-BUILD-SERVER/releases/download/') || !u.path.endsWith('.fap')) continue;
        matches.add(row);
      }
      return matches.length == 1 ? matches.single : null;
    } catch (_) {
      return null;
    }
  }
}
