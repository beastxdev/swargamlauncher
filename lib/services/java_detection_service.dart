import 'dart:io';

class JavaDetectionService {
  /// Tries to find a valid `java` executable by checking multiple sources in order:
  /// 1. JAVA_HOME environment variable
  /// 2. Running `where java` (Windows) / `which java` (Unix)
  /// 3. Scanning a broad list of common install paths
  Future<String?> autoDetectJavaPath() async {
    // 1. Check JAVA_HOME env var
    final javaHome = Platform.environment['JAVA_HOME'];
    if (javaHome != null && javaHome.isNotEmpty) {
      final exe = Platform.isWindows
          ? '$javaHome\\bin\\java.exe'
          : '$javaHome/bin/java';
      if (File(exe).existsSync()) return exe;
    }

    // 2. Run `where java` / `which java`
    try {
      final result = await Process.run(
        Platform.isWindows ? 'where' : 'which',
        ['java'],
        runInShell: true,
      );
      if (result.exitCode == 0) {
        final lines = result.stdout.toString().trim().split('\n');
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isNotEmpty && File(trimmed).existsSync()) {
            return trimmed;
          }
        }
      }
    } catch (_) {}

    // 3. Common install paths (Windows)
    if (Platform.isWindows) {
      final prefixes = [
        r'C:\Program Files\Java',
        r'C:\Program Files\Eclipse Adoptium',
        r'C:\Program Files\Microsoft',
        r'C:\Program Files\Zulu',
        r'C:\Program Files\BellSoft',
        r'C:\Program Files\Amazon Corretto',
        r'C:\Program Files (x86)\Java',
      ];

      for (final prefix in prefixes) {
        final dir = Directory(prefix);
        if (!dir.existsSync()) continue;
        final entries = dir.listSync().whereType<Directory>().toList()
          ..sort((a, b) => b.path.compareTo(a.path)); // prefer higher versions
        for (final entry in entries) {
          final exe = '${entry.path}\\bin\\java.exe';
          if (File(exe).existsSync()) return exe;
        }
      }
    }

    // 4. Common install paths (macOS / Linux)
    if (Platform.isMacOS || Platform.isLinux) {
      const paths = [
        '/usr/bin/java',
        '/usr/local/bin/java',
        '/opt/homebrew/bin/java',
        '/Library/Java/JavaVirtualMachines',
      ];
      for (final p in paths) {
        if (File(p).existsSync()) return p;
      }
    }

    return null;
  }

  /// Returns the java version string for a given executable, or null if invalid.
  Future<String?> getJavaVersion(String javaPath) async {
    try {
      final result = await Process.run(javaPath, ['-version'],
          runInShell: false, stderrEncoding: const SystemEncoding());
      final output = result.stderr.toString().trim();
      final match = RegExp(r'version "([^"]+)"').firstMatch(output);
      return match?.group(1);
    } catch (_) {
      return null;
    }
  }
}
