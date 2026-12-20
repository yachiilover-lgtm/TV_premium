import 'dart:convert';

import 'package:http/http.dart' as http;

/// A playable Internet Archive film whose licence and video file were checked.
class ArchiveFilm {
  const ArchiveFilm({
    required this.identifier,
    required this.title,
    required this.year,
    required this.description,
    required this.posterUrl,
    required this.streamUrl,
    required this.licenseLabel,
    required this.licenseUrl,
  });

  final String identifier;
  final String title;
  final String year;
  final String description;
  final String posterUrl;
  final String streamUrl;
  final String licenseLabel;
  final String licenseUrl;
}

class ArchiveCatalogService {
  ArchiveCatalogService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 18);

  /// Fail closed: unknown, non-commercial, and no-derivatives terms are not
  /// treated as an open playback licence.
  static ({String label, String url})? verifiedLicence(Map<String, dynamic> metadata) {
    // Only trust the dedicated licence URL field. Free-form rights text can
    // contain misleading phrases and must not be enough to mark a title open.
    final raw = (metadata['licenseurl'] ?? '').toString().trim();
    final publicDomain = RegExp(
      r'^https?://creativecommons\.org/publicdomain/mark/1\.0/?(?:\?.*)?$',
      caseSensitive: false,
    ).firstMatch(raw);
    if (publicDomain != null) {
      return (label: 'Public Domain', url: raw);
    }
    final match = RegExp(
      r'^https?://creativecommons\.org/licenses/(by|by-sa)/(2\.0|2\.5|3\.0|4\.0)/?(?:\?.*)?$',
      caseSensitive: false,
    ).firstMatch(raw);
    if (match == null) return null;
    final kind = match.group(1)!.toLowerCase();
    return (
      label: kind == 'by' ? 'Creative Commons Attribution' : 'Creative Commons Attribution-ShareAlike',
      url: raw,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);
    if (response.statusCode != 200) throw Exception('Internet Archive HTTP ${response.statusCode}');
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<ArchiveFilm>> search({String query = ''}) async {
    final terms = query.trim();
    final q = terms.isEmpty
        ? 'mediatype:movies'
        : 'mediatype:movies AND title:"${terms.replaceAll('"', '').replaceAll('\\', ' ')}"';
    final base = Uri.https('archive.org', '/advancedsearch.php', {
      'q': q,
      'rows': '16',
      'page': '1',
      'output': 'json',
    });
    // Advanced Search accepts repeated fl[] keys; a Map cannot represent them.
    final searchUri = Uri.parse(
      '${base.toString()}&sort%5B%5D=downloads%20desc'
      '&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=year',
    );
    final searchData = await _getJson(searchUri);
    final docs = ((searchData['response'] as Map?)?['docs'] as List?) ?? const [];
    final results = await Future.wait(docs.whereType<Map<String, dynamic>>().map(_loadFilm));
    return results.whereType<ArchiveFilm>().toList(growable: false);
  }

  Future<ArchiveFilm?> _loadFilm(Map<String, dynamic> doc) async {
    final identifier = doc['identifier'];
    if (identifier is! String || identifier.isEmpty) return null;
    try {
      final data = await _getJson(Uri.https('archive.org', '/metadata/$identifier'));
      final metadata = Map<String, dynamic>.from(data['metadata'] as Map? ?? const {});
      final licence = verifiedLicence(metadata);
      if (licence == null) return null;

      final files = (data['files'] as List? ?? const []).whereType<Map<String, dynamic>>();
      final playable = files.where((file) {
        final name = file['name'];
        final format = (file['format'] ?? '').toString().toLowerCase();
        return name is String && name.toLowerCase().endsWith('.mp4') &&
            (format.contains('mpeg4') || format.contains('h.264') ||
             format.contains('h264') || format.isEmpty);
      }).toList();
      if (playable.isEmpty) return null;
      final fileName = playable.first['name'] as String;
      final title = (metadata['title'] ?? doc['title'] ?? identifier).toString().trim();
      final yearValue = metadata['year'] ?? doc['year'] ?? '';
      final description = (metadata['description'] ?? '').toString()
          .replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      final encodedPath = fileName.split('/').map(Uri.encodeComponent).join('/');
      return ArchiveFilm(
        identifier: identifier,
        title: title.isEmpty ? identifier : title,
        year: yearValue.toString(),
        description: description.length > 900 ? '${description.substring(0, 900)}…' : description,
        posterUrl: 'https://archive.org/services/img/$identifier',
        streamUrl: 'https://archive.org/download/$identifier/$encodedPath',
        licenseLabel: licence.label,
        licenseUrl: licence.url,
      );
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}
,
      caseSensitive: false,
    ).firstMatch(value);
    if (publicDomain != null) {
      return (label: 'Public Domain', url: raw);
    }
    final match = RegExp(
      r'^https?://creativecommons\.org/licenses/(by|by-sa)/(2\.0|2\.5|3\.0|4\.0)/?(?:\?.*)?
    if (match == null) return null;
    final kind = match.group(1)!.toLowerCase();
    return (
      label: kind == 'by' ? 'Creative Commons Attribution' : 'Creative Commons Attribution-ShareAlike',
      url: match.group(0)!,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);
    if (response.statusCode != 200) throw Exception('Internet Archive HTTP ${response.statusCode}');
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<ArchiveFilm>> search({String query = ''}) async {
    final terms = query.trim();
    final q = terms.isEmpty
        ? 'mediatype:movies'
        : 'mediatype:movies AND title:"${terms.replaceAll('"', '').replaceAll('\\', ' ')}"';
    final base = Uri.https('archive.org', '/advancedsearch.php', {
      'q': q,
      'rows': '16',
      'page': '1',
      'output': 'json',
    });
    // Advanced Search accepts repeated fl[] keys; a Map cannot represent them.
    final searchUri = Uri.parse(
      '${base.toString()}&sort%5B%5D=downloads%20desc'
      '&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=year',
    );
    final searchData = await _getJson(searchUri);
    final docs = ((searchData['response'] as Map?)?['docs'] as List?) ?? const [];
    final results = await Future.wait(docs.whereType<Map<String, dynamic>>().map(_loadFilm));
    return results.whereType<ArchiveFilm>().toList(growable: false);
  }

  Future<ArchiveFilm?> _loadFilm(Map<String, dynamic> doc) async {
    final identifier = doc['identifier'];
    if (identifier is! String || identifier.isEmpty) return null;
    try {
      final data = await _getJson(Uri.https('archive.org', '/metadata/$identifier'));
      final metadata = Map<String, dynamic>.from(data['metadata'] as Map? ?? const {});
      final licence = verifiedLicence(metadata);
      if (licence == null) return null;

      final files = (data['files'] as List? ?? const []).whereType<Map<String, dynamic>>();
      final playable = files.where((file) {
        final name = file['name'];
        final format = (file['format'] ?? '').toString().toLowerCase();
        return name is String && name.toLowerCase().endsWith('.mp4') &&
            (format.contains('mpeg4') || format.contains('h.264') ||
             format.contains('h264') || format.isEmpty);
      }).toList();
      if (playable.isEmpty) return null;
      final fileName = playable.first['name'] as String;
      final title = (metadata['title'] ?? doc['title'] ?? identifier).toString().trim();
      final yearValue = metadata['year'] ?? doc['year'] ?? '';
      final description = (metadata['description'] ?? '').toString()
          .replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      final encodedPath = fileName.split('/').map(Uri.encodeComponent).join('/');
      return ArchiveFilm(
        identifier: identifier,
        title: title.isEmpty ? identifier : title,
        year: yearValue.toString(),
        description: description.length > 900 ? '${description.substring(0, 900)}…' : description,
        posterUrl: 'https://archive.org/services/img/$identifier',
        streamUrl: 'https://archive.org/download/$identifier/$encodedPath',
        licenseLabel: licence.label,
        licenseUrl: licence.url,
      );
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}
,
      caseSensitive: false,
    ).firstMatch(raw);
    if (match == null) return null;
    final kind = match.group(1)!.toLowerCase();
    return (
      label: kind == 'by' ? 'Creative Commons Attribution' : 'Creative Commons Attribution-ShareAlike',
      url: match.group(0)!,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(_timeout);
    if (response.statusCode != 200) throw Exception('Internet Archive HTTP ${response.statusCode}');
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<List<ArchiveFilm>> search({String query = ''}) async {
    final terms = query.trim();
    final q = terms.isEmpty
        ? 'mediatype:movies'
        : 'mediatype:movies AND title:"${terms.replaceAll('"', '').replaceAll('\\', ' ')}"';
    final base = Uri.https('archive.org', '/advancedsearch.php', {
      'q': q,
      'rows': '16',
      'page': '1',
      'output': 'json',
    });
    // Advanced Search accepts repeated fl[] keys; a Map cannot represent them.
    final searchUri = Uri.parse(
      '${base.toString()}&sort%5B%5D=downloads%20desc'
      '&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=year',
    );
    final searchData = await _getJson(searchUri);
    final docs = ((searchData['response'] as Map?)?['docs'] as List?) ?? const [];
    final results = await Future.wait(docs.whereType<Map<String, dynamic>>().map(_loadFilm));
    return results.whereType<ArchiveFilm>().toList(growable: false);
  }

  Future<ArchiveFilm?> _loadFilm(Map<String, dynamic> doc) async {
    final identifier = doc['identifier'];
    if (identifier is! String || identifier.isEmpty) return null;
    try {
      final data = await _getJson(Uri.https('archive.org', '/metadata/$identifier'));
      final metadata = Map<String, dynamic>.from(data['metadata'] as Map? ?? const {});
      final licence = verifiedLicence(metadata);
      if (licence == null) return null;

      final files = (data['files'] as List? ?? const []).whereType<Map<String, dynamic>>();
      final playable = files.where((file) {
        final name = file['name'];
        final format = (file['format'] ?? '').toString().toLowerCase();
        return name is String && name.toLowerCase().endsWith('.mp4') &&
            (format.contains('mpeg4') || format.contains('h.264') ||
             format.contains('h264') || format.isEmpty);
      }).toList();
      if (playable.isEmpty) return null;
      final fileName = playable.first['name'] as String;
      final title = (metadata['title'] ?? doc['title'] ?? identifier).toString().trim();
      final yearValue = metadata['year'] ?? doc['year'] ?? '';
      final description = (metadata['description'] ?? '').toString()
          .replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      final encodedPath = fileName.split('/').map(Uri.encodeComponent).join('/');
      return ArchiveFilm(
        identifier: identifier,
        title: title.isEmpty ? identifier : title,
        year: yearValue.toString(),
        description: description.length > 900 ? '${description.substring(0, 900)}…' : description,
        posterUrl: 'https://archive.org/services/img/$identifier',
        streamUrl: 'https://archive.org/download/$identifier/$encodedPath',
        licenseLabel: licence.label,
        licenseUrl: licence.url,
      );
    } catch (_) {
      return null;
    }
  }

  void dispose() => _client.close();
}
