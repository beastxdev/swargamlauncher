import 'dart:io';

class MinecraftProcessLauncher {
  Future<Process> launch({
    required String javaPath,
    required List<String> jvmArgs,
    required String mainClass,
    required List<String> gameArgs,
    required String workingDirectory,
  }) {
    return Process.start(
      javaPath,
      <String>[...jvmArgs, mainClass, ...gameArgs],
      workingDirectory: workingDirectory,
      runInShell: false,
    );
  }
}
