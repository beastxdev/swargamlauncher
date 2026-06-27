import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as p;

import '../utils/offline_uuid.dart';
import 'minecraft_process_launcher.dart';
import 'settings_manager.dart';

class LauncherService {
  LauncherService({required SettingsManager settingsManager})
      : _settingsManager = settingsManager;

  final SettingsManager _settingsManager;
  final MinecraftProcessLauncher _launcher = MinecraftProcessLauncher();

  Future<Process> launchOffline({
    required String username,
    required String javaPath,
    required String gameDirectory,
    required String version,
    int ramMb = 2048,
    List<String> customJvmArgs = const <String>[],
    String? serverAddress,
    int? serverPort,
  }) async {
    await _settingsManager.saveLastUsername(username);
    final javaFile = File(javaPath);
    if (!javaFile.existsSync()) {
      throw Exception('Java executable not found: $javaPath');
    }

    final versionJsonPath = p.join(gameDirectory, 'versions', version, '$version.json');
    final versionJsonFile = File(versionJsonPath);
    if (!versionJsonFile.existsSync()) {
      throw Exception('Version configuration not found. Please download version $version first.');
    }

    final content = await versionJsonFile.readAsString();
    final Map<String, dynamic> json = jsonDecode(content) as Map<String, dynamic>;

    final mainClass = json['mainClass'] as String? ?? 'net.minecraft.client.main.Main';
    final assetIndexMap = json['assetIndex'] as Map<String, dynamic>?;
    final assetIndex = assetIndexMap?['id'] as String? ?? 'legacy';

    // Parse libraries to build classpath
    final libraries = json['libraries'] as List<dynamic>? ?? [];
    final List<String> classpathEntries = [];

    for (final lib in libraries) {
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
            if (!osMatch) {
              allowed = (action == 'allow');
            }
          }
        }
      }

      if (!allowed) continue;

      final downloads = lib['downloads'] as Map<String, dynamic>?;
      if (downloads == null) continue;
      final artifact = downloads['artifact'] as Map<String, dynamic>?;
      if (artifact != null) {
        final path = artifact['path'] as String?;
        if (path != null) {
          classpathEntries.add(p.join(gameDirectory, 'libraries', path));
        }
      }
    }

    final clientJarPath = p.join(gameDirectory, 'versions', version, '$version.jar');
    if (!File(clientJarPath).existsSync()) {
      throw Exception('Client jar not found: $clientJarPath');
    }
    classpathEntries.add(clientJarPath);

    final missingLibs = classpathEntries.where((entry) => !File(entry).existsSync()).take(5).toList(growable: false);
    if (missingLibs.isNotEmpty) {
      throw Exception('Missing required libraries. Re-download files for $version.');
    }

    final classpath = classpathEntries.join(Platform.isWindows ? ';' : ':');
    final offlineUuid = OfflineUuid.generate(username);
    final nativesDir = Directory(p.join(gameDirectory, 'natives'));
    if (!nativesDir.existsSync()) {
      throw Exception('Natives folder not found. Download files again for $version.');
    }

    final jvmArgs = <String>[
      '-Xmx${ramMb}M',
      '-Xms512M',
      '-Djava.library.path=${nativesDir.path}',
      '-Dminecraft.launcher.brand=swargam-launcher',
      '-Dminecraft.launcher.version=1.0.0',
      '-cp',
      classpath,
      ...customJvmArgs,
    ];

    final gameArgs = <String>[
      '--username', username,
      '--version', version,
      '--gameDir', gameDirectory,
      '--assetsDir', p.join(gameDirectory, 'assets'),
      '--assetIndex', assetIndex,
      '--uuid', offlineUuid,
      '--accessToken', 'offline-token',
      '--userType', 'legacy',
      if (serverAddress != null && serverAddress.trim().isNotEmpty) ...[
        '--server', serverAddress.trim(),
        if (serverPort != null) ...['--port', serverPort.toString()],
      ],
    ];

    return _launcher.launch(
      javaPath: javaPath,
      jvmArgs: jvmArgs,
      mainClass: mainClass,
      gameArgs: gameArgs,
      workingDirectory: gameDirectory,
    );
  }
}
