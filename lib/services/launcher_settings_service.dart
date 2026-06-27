import '../models/launcher_settings.dart';
import 'settings_manager.dart';

class LauncherSettingsService {
  LauncherSettingsService(this._settingsManager);

  static const _settingsKeyPrefix = 'launcher_settings_';
  static const _usersKey = 'launcher_users';
  static const _globalSettingsKey = 'launcher_global_settings';
  final SettingsManager _settingsManager;

  Future<LauncherSettings> read({String? fallbackUsername}) async {
    final effectiveUsername = (fallbackUsername ?? 'Player').trim();
    await _settingsManager.saveLastUsername(effectiveUsername);
    return _readByUsername(effectiveUsername);
  }

  Future<LauncherSettings> readUserProfile(String username) async {
    final effectiveUsername = username.trim().isEmpty ? 'Player' : username.trim();
    return _readByUsername(effectiveUsername);
  }

  Future<List<LauncherSettings>> readAllUserProfiles() async {
    final users = await getUsers();
    final List<LauncherSettings> profiles = [];
    for (final user in users) {
      profiles.add(await readUserProfile(user));
    }
    return profiles;
  }

  Future<LauncherSettings> _readByUsername(String effectiveUsername) async {
    final key = _settingsKeyForUser(effectiveUsername);
    final raw = await _settingsManager.readJson(key);
    final globalJavaPath = await readGlobalJavaPath();
    if (raw == null) {
      final defaults = LauncherSettings.defaults(username: effectiveUsername)
          .copyWith(javaPath: globalJavaPath);
      await save(defaults);
      await _ensureUserExists(effectiveUsername);
      return defaults;
    }
    return LauncherSettings.fromJson(raw).copyWith(javaPath: globalJavaPath);
  }

  Future<void> save(LauncherSettings settings) async {
    final username = (settings.username ?? 'Player').trim();
    await _settingsManager.saveLastUsername(username);
    await _ensureUserExists(username);
    final globalJavaPath = await readGlobalJavaPath();
    await _settingsManager.saveJson(
      _settingsKeyForUser(username),
      settings.copyWith(javaPath: globalJavaPath).toJson(),
    );
  }

  Future<List<String>> getUsers() async {
    final users = await _settingsManager.readStringList(_usersKey);
    if (users.isEmpty) return const <String>['Player'];
    return users;
  }

  Future<LauncherSettings> createUser(String username) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) {
      throw Exception('Username cannot be empty.');
    }
    final settings = LauncherSettings.defaults(username: trimmed);
    await _settingsManager.saveLastUsername(trimmed);
    await save(settings);
    await _ensureUserExists(trimmed);
    return settings;
  }

  Future<String?> readGlobalJavaPath() async {
    final raw = await _settingsManager.readJson(_globalSettingsKey);
    final value = raw?['javaPath']?.toString();
    if (value != null && value.trim().isNotEmpty) {
      return value.trim();
    }

    // Backward-compatibility migration:
    // If global Java is not set yet, try to read it from the last active user profile.
    final lastUser = ((await _settingsManager.getLastUsername()) ?? 'Player').trim();
    final profileRaw = await _settingsManager.readJson(_settingsKeyForUser(lastUser));
    final legacyJava = profileRaw?['javaPath']?.toString();
    if (legacyJava != null && legacyJava.trim().isNotEmpty) {
      final migrated = legacyJava.trim();
      await saveGlobalJavaPath(migrated);
      return migrated;
    }

    return null;
  }

  Future<void> saveGlobalJavaPath(String? path) async {
    final trimmed = path?.trim();
    await _settingsManager.saveJson(_globalSettingsKey, <String, dynamic>{
      'javaPath': (trimmed == null || trimmed.isEmpty) ? null : trimmed,
    });
  }

  String _settingsKeyForUser(String username) {
    final safe = username.trim().isEmpty ? 'Player' : username.trim();
    return '$_settingsKeyPrefix$safe';
  }

  Future<void> _ensureUserExists(String username) async {
    final trimmed = username.trim();
    if (trimmed.isEmpty) return;
    final current = await _settingsManager.readStringList(_usersKey);
    if (!current.contains(trimmed)) {
      await _settingsManager.saveStringList(_usersKey, <String>[...current, trimmed]);
    }
  }
}
