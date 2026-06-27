import 'package:dio/dio.dart';

class ModrinthProject {
  const ModrinthProject({
    required this.id,
    required this.title,
    required this.slug,
    this.description,
    this.iconUrl,
    this.latestVersion,
    this.downloads,
  });

  final String id;
  final String title;
  final String slug;
  final String? description;
  final String? iconUrl;
  final String? latestVersion;
  final int? downloads;
}

class ModrinthService {
  ModrinthService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static const String _base = 'https://api.modrinth.com/v2';

  Future<List<ModrinthProject>> searchMods({
    required String query,
    required String gameVersion,
    String loader = 'fabric',
  }) async {
    final facets = '[["project_type:mod"],["categories:$loader"],["versions:$gameVersion"]]';
    final response = await _dio.get(
      '$_base/search',
      queryParameters: <String, dynamic>{
        'query': query,
        'limit': 20,
        'index': 'relevance',
        'facets': facets,
      },
    );

    final hits = (response.data['hits'] as List<dynamic>? ?? const <dynamic>[]);
    return hits
        .map((hit) {
          final map = hit as Map<String, dynamic>;
          return ModrinthProject(
            id: map['project_id']?.toString() ?? '',
            title: map['title']?.toString() ?? map['slug']?.toString() ?? 'Unknown Mod',
            slug: map['slug']?.toString() ?? '',
            description: map['description']?.toString(),
            iconUrl: map['icon_url']?.toString(),
            latestVersion: map['latest_version']?.toString(),
            downloads: (map['downloads'] as num?)?.toInt(),
          );
        })
        .where((p) => p.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<String> getLatestVersionJarUrl({
    required String projectId,
    required String gameVersion,
    String loader = 'fabric',
  }) async {
    final response = await _dio.get(
      '$_base/project/$projectId/version',
      queryParameters: <String, dynamic>{
        'game_versions': '["$gameVersion"]',
        'loaders': '["$loader"]',
      },
    );

    final versions = response.data as List<dynamic>? ?? const <dynamic>[];
    if (versions.isEmpty) {
      throw Exception('No compatible version found for Minecraft $gameVersion ($loader).');
    }

    for (final version in versions) {
      final files = (version['files'] as List<dynamic>? ?? const <dynamic>[]);
      for (final file in files) {
        final map = file as Map<String, dynamic>;
        final isPrimary = map['primary'] == true;
        final filename = map['filename']?.toString() ?? '';
        final url = map['url']?.toString() ?? '';
        if (isPrimary && filename.endsWith('.jar') && url.isNotEmpty) {
          return url;
        }
      }
    }

    throw Exception('No downloadable .jar found for selected mod.');
  }
}
