import '../models/user_profile.dart';
import '../utils/offline_uuid.dart';
import 'settings_manager.dart';

class OfflineAuthService {
  OfflineAuthService(this._settingsManager);

  final SettingsManager _settingsManager;

  Future<UserProfile> login(String username) async {
    final cleanName = username.trim();
    final offlineUuid = OfflineUuid.generate(cleanName);
    await _settingsManager.saveLastUsername(cleanName);
    return UserProfile(username: cleanName, offlineUuid: offlineUuid);
  }
}
