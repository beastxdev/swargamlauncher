import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../models/launcher_settings.dart';
import '../../models/mod_entry.dart';
import '../../models/server_entry.dart';
import '../../services/launcher_service.dart';
import '../../services/launcher_settings_service.dart';
import '../../services/mod_manager_service.dart';
import '../../services/offline_auth_service.dart';
import '../../services/server_service.dart';
import '../../services/settings_manager.dart';
import '../../services/minecraft_downloader.dart';

final settingsManagerProvider = Provider<SettingsManager>((ref) {
  return SettingsManager();
});

final offlineAuthServiceProvider = Provider<OfflineAuthService>((ref) {
  return OfflineAuthService(ref.read(settingsManagerProvider));
});

final startupProvider = FutureProvider<String?>((ref) async {
  final settings = ref.read(settingsManagerProvider);
  return settings.getLastUsername();
});

final launcherServiceProvider = Provider<LauncherService>((ref) {
  return LauncherService(
    settingsManager: ref.read(settingsManagerProvider),
  );
});

class DownloadState {
  const DownloadState({
    required this.phase,
    required this.progress,
    required this.currentFile,
    required this.isDownloading,
    this.error,
  });

  final String phase;
  final double progress;
  final String currentFile;
  final bool isDownloading;
  final String? error;

  static const initial = DownloadState(
    phase: 'Idle',
    progress: 0.0,
    currentFile: '',
    isDownloading: false,
  );
}

class DownloadNotifier extends StateNotifier<DownloadState> {
  DownloadNotifier() : super(DownloadState.initial);

  Future<void> startDownload(String gameDir, String version) async {
    state = const DownloadState(
      phase: 'Starting',
      progress: 0.0,
      currentFile: 'Starting downloader...',
      isDownloading: true,
    );

    try {
      final downloader = MinecraftDownloader(gameDir: gameDir);
      await for (final step in downloader.downloadVersion(version)) {
        state = DownloadState(
          phase: step.phase,
          progress: step.progress,
          currentFile: step.currentFile,
          isDownloading: step.phase != 'Completed',
          error: null,
        );
      }
    } catch (e) {
      state = DownloadState(
        phase: 'Error',
        progress: 0.0,
        currentFile: '',
        isDownloading: false,
        error: e.toString(),
      );
    }
  }
}

final downloadStateProvider = StateNotifierProvider<DownloadNotifier, DownloadState>((ref) {
  return DownloadNotifier();
});

final serverServiceProvider = Provider<ServerService>((ref) {
  return ServerService(ref.read(settingsManagerProvider));
});

final modManagerServiceProvider = Provider<ModManagerService>((ref) {
  return ModManagerService(ref.read(settingsManagerProvider));
});

final launcherSettingsServiceProvider = Provider<LauncherSettingsService>((ref) {
  return LauncherSettingsService(ref.read(settingsManagerProvider));
});

class LauncherSettingsNotifier extends StateNotifier<AsyncValue<LauncherSettings>> {
  LauncherSettingsNotifier(this._settingsService) : super(const AsyncValue.loading()) {
    load();
  }

  final LauncherSettingsService _settingsService;

  Future<void> load({String? username}) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      var s = await _settingsService.read(fallbackUsername: username);
      if (s.gameDirectory == '.minecraft') {
        final appDir = await getApplicationSupportDirectory();
        s = s.copyWith(gameDirectory: p.join(appDir.path, 'swargam_launcher', '.minecraft'));
      }
      return s;
    });
  }

  Future<void> save(LauncherSettings settings) async {
    await _settingsService.save(settings);
    state = AsyncValue.data(settings);
  }
}

final launcherSettingsProvider =
    StateNotifierProvider<LauncherSettingsNotifier, AsyncValue<LauncherSettings>>((ref) {
  return LauncherSettingsNotifier(ref.read(launcherSettingsServiceProvider));
});

class ServersNotifier extends StateNotifier<AsyncValue<List<ServerEntry>>> {
  ServersNotifier(this._serverService) : super(const AsyncValue.loading()) {
    load();
  }

  final ServerService _serverService;

  Future<void> load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_serverService.getServers);
  }

  Future<void> addServer(ServerEntry server) async {
    final current = state.valueOrNull ?? const <ServerEntry>[];
    final updated = <ServerEntry>[...current, server];
    await _serverService.saveServers(updated);
    state = AsyncValue.data(updated);
  }

  Future<void> toggleFavorite(ServerEntry server) async {
    final current = state.valueOrNull ?? const <ServerEntry>[];
    final updated = current
        .map((s) => s.host == server.host && s.port == server.port
            ? s.copyWith(favorite: !s.favorite)
            : s)
        .toList(growable: false);
    await _serverService.saveServers(updated);
    state = AsyncValue.data(updated);
  }
}

final serversProvider =
    StateNotifierProvider<ServersNotifier, AsyncValue<List<ServerEntry>>>((ref) {
  return ServersNotifier(ref.read(serverServiceProvider));
});

class ModsNotifier extends StateNotifier<AsyncValue<List<ModEntry>>> {
  ModsNotifier(this._modService) : super(const AsyncValue.loading()) {
    load();
  }

  final ModManagerService _modService;

  Future<void> load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_modService.getMods);
  }

  Future<void> addMod(String fileName) async {
    await _modService.addMod(fileName);
    await load();
  }

  Future<void> toggleMod(ModEntry mod) async {
    await _modService.toggleMod(mod);
    await load();
  }
}

final modsProvider = StateNotifierProvider<ModsNotifier, AsyncValue<List<ModEntry>>>((ref) {
  return ModsNotifier(ref.read(modManagerServiceProvider));
});
