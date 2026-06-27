import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/app_providers.dart';
import '../models/launcher_settings.dart';
import '../services/java_detection_service.dart';
import '../widgets/glass_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _javaController = TextEditingController();
  final _gameDirController = TextEditingController();
  final _versionController = TextEditingController();
  final _jvmArgsController = TextEditingController();
  final _userController = TextEditingController();
  double _ram = 2048;
  bool _initialized = false;
  String? _boundUsername;
  bool _globalJavaInitialized = false;
  bool _usersLoaded = false;
  bool _detecting = false;
  String? _javaVersion;
  String _loaderType = 'vanilla';
  List<String> _users = const <String>[];
  String? _selectedUser;
  final _javaDetector = JavaDetectionService();

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await _loadUsers();
      await _loadGlobalJavaPath();
    });
  }

  @override
  void dispose() {
    _javaController.dispose();
    _gameDirController.dispose();
    _versionController.dispose();
    _jvmArgsController.dispose();
    _userController.dispose();
    super.dispose();
  }

  void _bind(LauncherSettings settings) {
    final incomingUser = settings.username ?? 'Player';
    if (_initialized && _boundUsername == incomingUser) {
      return;
    }
    _gameDirController.text = settings.gameDirectory;
    _versionController.text = settings.minecraftVersion;
    _jvmArgsController.text = settings.customJvmArgs;
    _ram = settings.maxRamMb.toDouble();
    _loaderType = settings.loaderType;
    _selectedUser = settings.username ?? 'Player';
    _boundUsername = incomingUser;
    _initialized = true;

  }

  Future<void> _loadGlobalJavaPath() async {
    final javaPath = await ref.read(launcherSettingsServiceProvider).readGlobalJavaPath();
    if (!mounted) return;
    setState(() {
      _javaController.text = javaPath ?? '';
      _globalJavaInitialized = true;
    });
    if ((javaPath ?? '').isNotEmpty) {
      await _checkJavaVersion(javaPath!);
    } else {
      setState(() => _javaVersion = null);
    }
  }

  Future<void> _loadUsers() async {
    final service = ref.read(launcherSettingsServiceProvider);
    final users = await service.getUsers();
    if (!mounted) return;
    setState(() {
      _users = users;
      _selectedUser ??= users.first;
      _usersLoaded = true;
    });
  }

  Future<void> _switchUser(String username) async {
    await ref.read(launcherSettingsProvider.notifier).load(username: username);
    await _loadUsers();
  }

  Future<void> _addUser() async {
    final name = _userController.text.trim();
    if (name.isEmpty) return;
    await ref.read(launcherSettingsServiceProvider).createUser(name);
    _userController.clear();
    await _switchUser(name);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('User profile "$name" created')),
    );
  }

  Future<void> _checkJavaVersion(String path) async {
    final version = await _javaDetector.getJavaVersion(path);
    if (mounted) setState(() => _javaVersion = version);
  }

  Future<void> _autoDetect() async {
    setState(() {
      _detecting = true;
      _javaVersion = null;
    });
    final path = await _javaDetector.autoDetectJavaPath();
    if (!mounted) return;
    if (path != null) {
      _javaController.text = path;
      await ref.read(launcherSettingsServiceProvider).saveGlobalJavaPath(path);
      final version = await _javaDetector.getJavaVersion(path);
      if (mounted) {
        setState(() {
          _detecting = false;
          _javaVersion = version;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Global Java path updated')),
        );
      }
    } else {
      setState(() {
        _detecting = false;
        _javaVersion = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Java not found. Please install Java or set path manually.')),
      );
    }
  }

  Future<void> _browse() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['exe', ''],
      dialogTitle: 'Select java.exe',
      initialDirectory: r'C:\Program Files',
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      _javaController.text = path;
      await ref.read(launcherSettingsServiceProvider).saveGlobalJavaPath(path);
      await _checkJavaVersion(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Global Java path updated')),
      );
    }
  }

  Future<void> _save() async {
    final current = ref.read(launcherSettingsProvider).valueOrNull;
    if (current == null) return;

    final targetUser = (_selectedUser ?? current.username ?? 'Player').trim();
    final next = current.copyWith(
      username: targetUser,
      gameDirectory: _gameDirController.text.trim().isEmpty
          ? current.gameDirectory
          : _gameDirController.text.trim(),
      minecraftVersion: _versionController.text.trim().isEmpty
          ? '1.20.1'
          : _versionController.text.trim(),
      loaderType: _loaderType,
      maxRamMb: _ram.round(),
      customJvmArgs: _jvmArgsController.text.trim(),
    );

    await ref.read(launcherSettingsServiceProvider).saveGlobalJavaPath(_javaController.text);
    await ref.read(launcherSettingsServiceProvider).save(next);
    await ref.read(launcherSettingsProvider.notifier).load(username: targetUser);
    await _loadGlobalJavaPath();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Settings saved for $targetUser (global Java updated)')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(launcherSettingsProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: settings.when(
        data: (value) {
          _bind(value);
          if (!_globalJavaInitialized || !_usersLoaded) {
            Future.microtask(() async {
              if (!_usersLoaded) await _loadUsers();
              if (!_globalJavaInitialized) await _loadGlobalJavaPath();
            });
          }
          return ListView(
            children: [
              const Text('Settings', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                'Configure your Java installation and game preferences.',
                style: TextStyle(color: Colors.grey[400], fontSize: 13),
              ),
              const SizedBox(height: 20),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('User Profiles',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _selectedUser,
                      decoration: const InputDecoration(
                        labelText: 'Active User',
                        prefixIcon: Icon(Icons.person_rounded),
                      ),
                      items: _users
                          .map((user) => DropdownMenuItem<String>(
                                value: user,
                                child: Text(user),
                              ))
                          .toList(growable: false),
                      onChanged: (value) async {
                        if (value == null) return;
                        setState(() {
                          _selectedUser = value;
                          _initialized = false;
                          _javaVersion = null;
                        });
                        await _switchUser(value);
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _userController,
                            decoration: const InputDecoration(
                              labelText: 'Add New User',
                              hintText: 'Enter username',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _addUser,
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── Java Path ──────────────────────────────────────────────
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Java Runtime',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      'Points to your java.exe executable. Java 17+ is required for 1.17+.',
                      style: TextStyle(color: Colors.grey[400], fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _javaController,
                            decoration: const InputDecoration(
                              labelText: 'Java Path',
                              hintText: r'C:\Program Files\Java\jdk-21\bin\java.exe',
                              prefixIcon: Icon(Icons.coffee_rounded),
                            ),
                            onChanged: (v) {
                              if (_javaVersion != null) setState(() => _javaVersion = null);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: _browse,
                          icon: const Icon(Icons.folder_open_rounded),
                          tooltip: 'Browse for java.exe',
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: _detecting ? null : _autoDetect,
                          icon: _detecting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.search_rounded, size: 16),
                          label: Text(_detecting ? 'Detecting...' : 'Auto-detect Java'),
                        ),
                        const SizedBox(width: 12),
                        if (_javaVersion != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF27C1A8).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF27C1A8).withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.check_circle_rounded,
                                    size: 14, color: Color(0xFF27C1A8)),
                                const SizedBox(width: 6),
                                Text(
                                  'Java $_javaVersion',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF27C1A8),
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // ── Game Settings ──────────────────────────────────────────
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Game Settings',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _gameDirController,
                      decoration: const InputDecoration(
                        labelText: 'Game Directory',
                        prefixIcon: Icon(Icons.folder_rounded),
                        helperText: 'Where versions, libraries and assets are stored.',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _versionController,
                      decoration: const InputDecoration(
                        labelText: 'Minecraft Version',
                        prefixIcon: Icon(Icons.tag_rounded),
                        hintText: '1.20.1',
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      value: _loaderType,
                      decoration: const InputDecoration(
                        labelText: 'Loader Type',
                        prefixIcon: Icon(Icons.extension_rounded),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'vanilla', child: Text('Vanilla')),
                        DropdownMenuItem(value: 'fabric', child: Text('Fabric')),
                        DropdownMenuItem(value: 'forge', child: Text('Forge')),
                        DropdownMenuItem(value: 'neoforge', child: Text('NeoForge')),
                        DropdownMenuItem(value: 'quilt', child: Text('Quilt')),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _loaderType = value);
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('RAM Allocation',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_ram.round()} MB',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, color: Color(0xFF27C1A8)),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      min: 512,
                      max: 8192,
                      divisions: 15,
                      value: _ram,
                      label: '${_ram.round()} MB',
                      onChanged: (v) => setState(() => _ram = v),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _jvmArgsController,
                      decoration: const InputDecoration(
                        labelText: 'Custom JVM Args (optional)',
                        hintText: '-XX:+UseG1GC -XX:MaxGCPauseMillis=200',
                        prefixIcon: Icon(Icons.code_rounded),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_rounded, color: Colors.black),
                label: const Text('Save Settings'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Failed to load settings: $e')),
      ),
    );
  }
}
