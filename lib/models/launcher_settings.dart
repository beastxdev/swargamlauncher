class LauncherSettings {
  static const Object _unset = Object();
  const LauncherSettings({
    required this.username,
    required this.gameDirectory,
    required this.javaPath,
    required this.maxRamMb,
    required this.minecraftVersion,
    required this.loaderType,
    required this.customJvmArgs,
  });

  factory LauncherSettings.defaults({String? username}) {
    return LauncherSettings(
      username: username,
      gameDirectory: '.minecraft',
      javaPath: null,
      maxRamMb: 2048,
      minecraftVersion: '1.20.1',
      loaderType: 'vanilla',
      customJvmArgs: '',
    );
  }

  final String? username;
  final String gameDirectory;
  final String? javaPath;
  final int maxRamMb;
  final String minecraftVersion;
  final String loaderType;
  final String customJvmArgs;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'username': username,
      'gameDirectory': gameDirectory,
      'javaPath': javaPath,
      'maxRamMb': maxRamMb,
      'minecraftVersion': minecraftVersion,
      'loaderType': loaderType,
      'customJvmArgs': customJvmArgs,
    };
  }

  factory LauncherSettings.fromJson(Map<String, dynamic> json) {
    return LauncherSettings(
      username: json['username']?.toString(),
      gameDirectory: (json['gameDirectory'] ?? '.minecraft').toString(),
      javaPath: json['javaPath']?.toString(),
      maxRamMb: (json['maxRamMb'] as num?)?.toInt() ?? 2048,
      minecraftVersion: (json['minecraftVersion'] ?? '1.20.1').toString(),
      loaderType: (json['loaderType'] ?? 'vanilla').toString(),
      customJvmArgs: (json['customJvmArgs'] ?? '').toString(),
    );
  }

  LauncherSettings copyWith({
    Object? username = _unset,
    String? gameDirectory,
    Object? javaPath = _unset,
    int? maxRamMb,
    String? minecraftVersion,
    String? loaderType,
    String? customJvmArgs,
  }) {
    return LauncherSettings(
      username: identical(username, _unset) ? this.username : username as String?,
      gameDirectory: gameDirectory ?? this.gameDirectory,
      javaPath: identical(javaPath, _unset) ? this.javaPath : javaPath as String?,
      maxRamMb: maxRamMb ?? this.maxRamMb,
      minecraftVersion: minecraftVersion ?? this.minecraftVersion,
      loaderType: loaderType ?? this.loaderType,
      customJvmArgs: customJvmArgs ?? this.customJvmArgs,
    );
  }
}
