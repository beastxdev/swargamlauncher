import 'dart:io';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:archive/archive.dart';

class DownloadStep {
  const DownloadStep({
    required this.phase,
    required this.progress,
    required this.currentFile,
  });

  final String phase;
  final double progress;
  final String currentFile;
}

class MinecraftDownloader {
  MinecraftDownloader({required this.gameDir}) : _dio = Dio();

  final String gameDir;
  final Dio _dio;

  static const String _manifestUrl = 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json';
  static const String _assetBaseUrl = 'https://resources.download.minecraft.net';

  // Helper to ensure parent directory exists
  void _ensureDir(String filePath) {
    final dir = Directory(p.dirname(filePath));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
  }

  // Parse and download the Minecraft game files
  Stream<DownloadStep> downloadVersion(String version) async* {
    yield DownloadStep(
      phase: 'Initializing',
      progress: 0.0,
      currentFile: 'Fetching version manifest...',
    );

    final manifestPath = p.join(gameDir, 'version_manifest.json');
    _ensureDir(manifestPath);

    try {
      await _dio.download(_manifestUrl, manifestPath);
    } catch (e) {
      // If offline but manifest already exists, we can still proceed
      if (!File(manifestPath).existsSync()) {
        throw Exception('Failed to download version manifest: $e');
      }
    }

    yield DownloadStep(
      phase: 'Resolving Version',
      progress: 0.05,
      currentFile: 'Reading version details...',
    );

    // Read manifest to find version details URL
    final manifestContent = await File(manifestPath).readAsString();
    // Simple regex or parser to extract URL for the version
    // Find: "id": "1.20.1", "url": "..."
    final versionEscaped = RegExp.escape(version);
    final versionRegExp = RegExp(
      '"id"\\s*:\\s*"$versionEscaped"\\s*,\\s*"type"\\s*:\\s*"[^"]*"\\s*,\\s*"url"\\s*:\\s*"([^"]*)"',
    );
    final match = versionRegExp.firstMatch(manifestContent);
    if (match == null) {
      throw Exception('Version $version not found in manifest.');
    }
    final versionJsonUrl = match.group(1)!;

    final versionJsonPath = p.join(gameDir, 'versions', version, '$version.json');
    _ensureDir(versionJsonPath);

    yield DownloadStep(
      phase: 'Downloading Version JSON',
      progress: 0.1,
      currentFile: '$version.json',
    );

    try {
      await _dio.download(versionJsonUrl, versionJsonPath);
    } catch (e) {
      if (!File(versionJsonPath).existsSync()) {
        throw Exception('Failed to download version JSON: $e');
      }
    }

    // Parse the version JSON using JSON decoding
    final versionContent = await File(versionJsonPath).readAsString();
    final Map<String, dynamic> versionJson = jsonDecode(versionContent) as Map<String, dynamic>;

    if (versionJson.isEmpty) {
      throw Exception('Failed to parse version JSON.');
    }

    // 1. Download Client JAR
    yield DownloadStep(
      phase: 'Client Jar',
      progress: 0.15,
      currentFile: '$version.jar',
    );

    final clientJarPath = p.join(gameDir, 'versions', version, '$version.jar');
    _ensureDir(clientJarPath);

    final downloads = versionJson['downloads'] as Map<String, dynamic>?;
    final clientDownload = downloads?['client'] as Map<String, dynamic>?;
    final clientUrl = clientDownload?['url'] as String?;

    if (clientUrl != null) {
      if (!File(clientJarPath).existsSync()) {
        await _dio.download(clientUrl, clientJarPath);
      }
    }

    // 2. Download Libraries
    yield DownloadStep(
      phase: 'Libraries',
      progress: 0.2,
      currentFile: 'Analyzing libraries...',
    );

    final librariesList = versionJson['libraries'] as List<dynamic>? ?? [];
    final List<Map<String, String>> librariesToDownload = [];
    final List<String> nativeLibrariesToExtract = [];

    for (final lib in librariesList) {
      final downloads = lib['downloads'] as Map<String, dynamic>?;
      if (downloads == null) continue;

      // Check if there are rules
      final rules = lib['rules'] as List<dynamic>?;
      bool allowed = true;
      if (rules != null) {
        allowed = false;
        bool osMatch = false;
        for (final rule in rules) {
          final action = rule['action'] as String?;
          final osRule = rule['os'] as Map<String, dynamic>?;
          if (osRule != null) {
            final osName = osRule['name'] as String?;
            if (osName == 'windows' && Platform.isWindows) {
              osMatch = true;
              allowed = (action == 'allow');
            } else if (osName == 'osx' && Platform.isMacOS) {
              osMatch = true;
              allowed = (action == 'allow');
            } else if (osName == 'linux' && Platform.isLinux) {
              osMatch = true;
              allowed = (action == 'allow');
            }
          } else {
            // Default rule without OS constraint
            if (!osMatch) {
              allowed = (action == 'allow');
            }
          }
        }
      }

      if (!allowed) continue;

      // Check for normal artifact
      final artifact = downloads['artifact'] as Map<String, dynamic>?;
      if (artifact != null) {
        final url = artifact['url'] as String?;
        final path = artifact['path'] as String?;
        if (url != null && path != null) {
          librariesToDownload.add({
            'url': url,
            'path': p.join(gameDir, 'libraries', path),
          });
        }
      }

      // Check for natives classifier (for older Minecraft versions or special cases)
      final classifiers = downloads['classifiers'] as Map<String, dynamic>?;
      if (classifiers != null) {
        String? nativesKey;
        if (Platform.isWindows) {
          nativesKey = 'natives-windows';
        } else if (Platform.isMacOS) {
          nativesKey = 'natives-osx';
        } else if (Platform.isLinux) {
          nativesKey = 'natives-linux';
        }

        if (nativesKey != null && classifiers.containsKey(nativesKey)) {
          final nativeArtifact = classifiers[nativesKey] as Map<String, dynamic>?;
          final url = nativeArtifact?['url'] as String?;
          final path = nativeArtifact?['path'] as String?;
          if (url != null && path != null) {
            final savePath = p.join(gameDir, 'libraries', path);
            librariesToDownload.add({
              'url': url,
              'path': savePath,
            });
            nativeLibrariesToExtract.add(savePath);
          }
        }
      }
    }

    // Download libraries in batches of 8 to avoid socket starvation
    int downloadedLibs = 0;
    final totalLibs = librariesToDownload.length;
    const int libBatchSize = 8;

    for (var i = 0; i < totalLibs; i += libBatchSize) {
      final end = (i + libBatchSize < totalLibs) ? i + libBatchSize : totalLibs;
      final batch = librariesToDownload.sublist(i, end);

      await Future.wait(batch.map((lib) async {
        final url = lib['url']!;
        final path = lib['path']!;
        _ensureDir(path);
        if (!File(path).existsSync()) {
          try {
            await _dio.download(url, path);
          } catch (_) {
            // Log/ignore individual failures or retry
          }
        }
      }));

      downloadedLibs += batch.length;
      yield DownloadStep(
        phase: 'Libraries',
        progress: 0.2 + (0.3 * (downloadedLibs / totalLibs)),
        currentFile: 'Downloading libraries ($downloadedLibs/$totalLibs)...',
      );
    }

    // Extract native libraries
    yield DownloadStep(
      phase: 'Natives Extraction',
      progress: 0.5,
      currentFile: 'Extracting natives...',
    );

    final nativesDir = p.join(gameDir, 'natives');
    final dir = Directory(nativesDir);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    // Also scan library files containing "natives" in the path or name
    // because in 1.19+ they might be included in libraries and we can extract them
    final allDownloadedFiles = Directory(p.join(gameDir, 'libraries'))
        .listSync(recursive: true)
        .whereType<File>()
        .toList();

    for (final file in allDownloadedFiles) {
      final name = p.basename(file.path);
      if (name.contains('natives') && name.endsWith('.jar')) {
        nativeLibrariesToExtract.add(file.path);
      }
    }

    for (final nativeJar in nativeLibrariesToExtract.toSet()) {
      if (!File(nativeJar).existsSync()) continue;
      try {
        final bytes = await File(nativeJar).readAsBytes();
        final archive = ZipDecoder().decodeBytes(bytes);
        for (final zipFile in archive) {
          if (zipFile.isFile) {
            final fileName = zipFile.name;
            final isNativeLib = fileName.endsWith('.dll') ||
                fileName.endsWith('.so') ||
                fileName.endsWith('.dylib') ||
                fileName.endsWith('.jnilib');
            if (isNativeLib) {
              final outPath = p.join(nativesDir, p.basename(fileName));
              final data = zipFile.content as List<int>;
              await File(outPath).writeAsBytes(data);
            }
          }
        }
      } catch (_) {
        // Ignored if extraction fails on minor elements
      }
    }

    // 3. Download Assets
    yield DownloadStep(
      phase: 'Assets Index',
      progress: 0.55,
      currentFile: 'Fetching assets index...',
    );

    final assetIndexMap = versionJson['assetIndex'] as Map<String, dynamic>?;
    final assetId = assetIndexMap?['id'] as String? ?? 'legacy';
    final assetIndexUrl = assetIndexMap?['url'] as String?;

    final assetIndexPath = p.join(gameDir, 'assets', 'indexes', '$assetId.json');
    _ensureDir(assetIndexPath);

    if (assetIndexUrl != null) {
      try {
        await _dio.download(assetIndexUrl, assetIndexPath);
      } catch (e) {
        if (!File(assetIndexPath).existsSync()) {
          throw Exception('Failed to download asset index: $e');
        }
      }
    }

    // Read assetIndex to download individual assets
    final assetIndexContent = await File(assetIndexPath).readAsString();
    final Map<String, dynamic> assetIndexJson = jsonDecode(assetIndexContent) as Map<String, dynamic>;

    final objects = assetIndexJson['objects'] as Map<String, dynamic>? ?? {};
    final List<Map<String, String>> assetsToDownload = [];

    for (final entry in objects.entries) {
      final obj = entry.value as Map<String, dynamic>;
      final hash = obj['hash'] as String?;
      if (hash == null) continue;
      final twoChars = hash.substring(0, 2);
      final assetUrl = '$_assetBaseUrl/$twoChars/$hash';
      final assetSavePath = p.join(gameDir, 'assets', 'objects', twoChars, hash);
      assetsToDownload.add({
        'url': assetUrl,
        'path': assetSavePath,
      });
    }

    // Download assets in batches of 16 (assets are small, so larger batch size is faster)
    int downloadedAssets = 0;
    final totalAssets = assetsToDownload.length;
    const int assetBatchSize = 16;

    for (var i = 0; i < totalAssets; i += assetBatchSize) {
      final end = (i + assetBatchSize < totalAssets) ? i + assetBatchSize : totalAssets;
      final batch = assetsToDownload.sublist(i, end);

      await Future.wait(batch.map((asset) async {
        final url = asset['url']!;
        final path = asset['path']!;
        _ensureDir(path);
        if (!File(path).existsSync()) {
          try {
            await _dio.download(url, path);
          } catch (_) {
            // Ignore asset download failures for single files
          }
        }
      }));

      downloadedAssets += batch.length;
      if (downloadedAssets % 64 == 0 || downloadedAssets == totalAssets) {
        yield DownloadStep(
          phase: 'Assets',
          progress: 0.6 + (0.4 * (downloadedAssets / totalAssets)),
          currentFile: 'Downloading assets ($downloadedAssets/$totalAssets)...',
        );
      }
    }

    yield DownloadStep(
      phase: 'Completed',
      progress: 1.0,
      currentFile: 'All files downloaded successfully!',
    );
  }
}
