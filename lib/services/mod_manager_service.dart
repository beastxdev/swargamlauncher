import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/mod_entry.dart';
import 'settings_manager.dart';

class ModManagerService {
  ModManagerService(this._settingsManager);

  final SettingsManager _settingsManager;

  Future<String> getModsPath() async {
    final lastUsername = (await _settingsManager.getLastUsername()) ?? 'Player';
    final raw = await _settingsManager.readJson('launcher_settings_$lastUsername') ??
        await _settingsManager.readJson('launcher_settings');
    String gameDir = '.minecraft';
    if (raw != null) {
      gameDir = (raw['gameDirectory'] ?? '.minecraft').toString();
    }
    if (gameDir == '.minecraft') {
      final appDir = await getApplicationSupportDirectory();
      gameDir = p.join(appDir.path, 'swargam_launcher', '.minecraft');
    }
    final modsPath = p.join(gameDir, 'mods');
    final dir = Directory(modsPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return modsPath;
  }

  Future<String> getModsPathForGameDirectory(String gameDir) async {
    var resolved = gameDir.trim();
    if (resolved.isEmpty || resolved == '.minecraft') {
      final appDir = await getApplicationSupportDirectory();
      resolved = p.join(appDir.path, 'swargam_launcher', '.minecraft');
    }
    final modsPath = p.join(resolved, 'mods');
    final dir = Directory(modsPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return modsPath;
  }

  Future<List<ModEntry>> getMods() async {
    final modsPath = await getModsPath();
    return _readModsFromPath(modsPath);
  }

  Future<List<ModEntry>> getModsForGameDirectory(String gameDir) async {
    final modsPath = await getModsPathForGameDirectory(gameDir);
    return _readModsFromPath(modsPath);
  }

  Future<List<ModEntry>> _readModsFromPath(String modsPath) async {
    final dir = Directory(modsPath);
    if (!dir.existsSync()) return const [];

    final List<ModEntry> mods = [];
    final files = dir.listSync();

    for (final file in files) {
      if (file is File) {
        final name = p.basename(file.path);
        if (name.endsWith('.jar')) {
          mods.add(ModEntry(fileName: name, enabled: true));
        } else if (name.endsWith('.jar.disabled')) {
          // Remove the .disabled suffix for display, but remember it is disabled
          mods.add(ModEntry(fileName: name.replaceAll('.jar.disabled', '.jar'), enabled: false));
        }
      }
    }

    return mods;
  }

  Future<void> toggleMod(ModEntry mod) async {
    final modsPath = await getModsPath();
    await _toggleAtPath(modsPath, mod);
  }

  Future<void> toggleModForGameDirectory(String gameDir, ModEntry mod) async {
    final modsPath = await getModsPathForGameDirectory(gameDir);
    await _toggleAtPath(modsPath, mod);
  }

  Future<void> _toggleAtPath(String modsPath, ModEntry mod) async {
    if (mod.enabled) {
      // It was enabled (mod.fileName ends with .jar). We disable it.
      final oldPath = p.join(modsPath, mod.fileName);
      final newPath = p.join(modsPath, '${mod.fileName}.disabled');
      final file = File(oldPath);
      if (file.existsSync()) {
        await file.rename(newPath);
      }
    } else {
      // It was disabled. We enable it.
      final oldPath = p.join(modsPath, '${mod.fileName}.disabled');
      final newPath = p.join(modsPath, mod.fileName);
      final file = File(oldPath);
      if (file.existsSync()) {
        await file.rename(newPath);
      }
    }
  }

  Future<void> addMod(String sourcePathOrName) async {
    final modsPath = await getModsPath();
    await _addFileToPath(modsPath, sourcePathOrName);
  }

  Future<void> addModForGameDirectory(String gameDir, String sourcePathOrName) async {
    final modsPath = await getModsPathForGameDirectory(gameDir);
    await _addFileToPath(modsPath, sourcePathOrName);
  }

  Future<void> addDownloadedModForGameDirectory(String gameDir, String fileName, List<int> bytes) async {
    final modsPath = await getModsPathForGameDirectory(gameDir);
    final destPath = p.join(modsPath, fileName);
    await File(destPath).writeAsBytes(bytes, flush: true);
  }

  Future<void> _addFileToPath(String modsPath, String sourcePathOrName) async {
    final sourceFile = File(sourcePathOrName);

    if (!sourceFile.existsSync()) {
      throw Exception('Selected mod file does not exist.');
    }

    final baseName = p.basename(sourcePathOrName).toLowerCase();
    if (!baseName.endsWith('.jar')) {
      throw Exception('Only .jar mod files are supported.');
    }

    final destPath = p.join(modsPath, p.basename(sourcePathOrName));
    if (p.normalize(sourceFile.path) == p.normalize(destPath)) {
      return;
    }
    await sourceFile.copy(destPath);
  }

  // Legacy method to keep compatibility with providers if any
  Future<void> saveMods(List<ModEntry> mods) async {
    // No-op because our methods directly mutate the filesystem.
  }
}
