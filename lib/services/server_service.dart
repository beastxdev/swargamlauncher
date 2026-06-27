import '../models/server_entry.dart';
import 'settings_manager.dart';

class ServerService {
  ServerService(this._settingsManager);

  static const _serversKey = 'saved_servers';
  final SettingsManager _settingsManager;

  Future<List<ServerEntry>> getServers() async {
    final raw = await _settingsManager.readJsonList(_serversKey);
    return raw.map(ServerEntry.fromJson).toList(growable: false);
  }

  Future<void> saveServers(List<ServerEntry> servers) {
    return _settingsManager.saveJsonList(
      _serversKey,
      servers.map((s) => s.toJson()).toList(growable: false),
    );
  }
}
