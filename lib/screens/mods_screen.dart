import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/state/app_providers.dart';
import '../models/launcher_settings.dart';
import '../models/mod_entry.dart';
import '../services/modrinth_service.dart';
import '../widgets/glass_card.dart';

class ModsScreen extends ConsumerStatefulWidget {
  const ModsScreen({super.key});

  @override
  ConsumerState<ModsScreen> createState() => _ModsScreenState();
}

class _ModsScreenState extends ConsumerState<ModsScreen> {
  final _modrinth = ModrinthService();
  final _searchController = TextEditingController();
  final _dio = Dio();

  List<LauncherSettings> _profiles = const <LauncherSettings>[];
  LauncherSettings? _selectedProfile;
  List<ModEntry> _installedMods = const <ModEntry>[];
  List<ModrinthProject> _searchResults = const <ModrinthProject>[];
  bool _loadingProfiles = true;
  bool _loadingMods = false;
  bool _searching = false;
  bool _installing = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await _loadProfiles();
    if (_selectedProfile != null) {
      await _loadInstalledMods(_selectedProfile!);
    }
  }

  Future<void> _loadProfiles() async {
    setState(() => _loadingProfiles = true);
    try {
      final profiles = await ref.read(launcherSettingsServiceProvider).readAllUserProfiles();
      setState(() {
        _profiles = profiles;
        _selectedProfile ??= profiles.isNotEmpty ? profiles.first : null;
      });
    } catch (e) {
      setState(() => _status = 'Failed to load profiles: $e');
    } finally {
      if (mounted) setState(() => _loadingProfiles = false);
    }
  }

  Future<void> _loadInstalledMods(LauncherSettings profile) async {
    setState(() => _loadingMods = true);
    try {
      final mods = await ref.read(modManagerServiceProvider).getModsForGameDirectory(profile.gameDirectory);
      setState(() => _installedMods = mods);
    } catch (e) {
      setState(() => _status = 'Failed to load mods: $e');
    } finally {
      if (mounted) setState(() => _loadingMods = false);
    }
  }

  Future<void> _search() async {
    final profile = _selectedProfile;
    final query = _searchController.text.trim();
    if (profile == null || query.isEmpty) return;
    setState(() {
      _searching = true;
      _status = null;
    });
    try {
      final items = await _modrinth.searchMods(
        query: query,
        gameVersion: profile.minecraftVersion,
        loader: profile.loaderType,
      );
      setState(() => _searchResults = items);
    } catch (e) {
      setState(() => _status = 'Search failed: $e');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _toggleMod(ModEntry mod) async {
    final profile = _selectedProfile;
    if (profile == null) return;
    await ref.read(modManagerServiceProvider).toggleModForGameDirectory(profile.gameDirectory, mod);
    await _loadInstalledMods(profile);
  }

  Future<void> _addLocalMod() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['jar'],
      dialogTitle: 'Select mod .jar',
    );
    final source = result?.files.single.path;
    if (source == null || source.trim().isEmpty) return;
    final target = await _askTargetProfile();
    if (target == null) return;
    if (target.loaderType == 'vanilla') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Mods require Fabric/Forge/NeoForge/Quilt. "${target.username}" is set to vanilla.')),
      );
      return;
    }
    try {
      await ref.read(modManagerServiceProvider).addModForGameDirectory(target.gameDirectory, source);
      if (_selectedProfile?.username == target.username) {
        await _loadInstalledMods(target);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added mod to ${target.username}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to add mod: $e')),
      );
    }
  }

  Future<void> _installFromModrinth(ModrinthProject project) async {
    final target = await _askTargetProfile();
    if (target == null) return;
    if (target.loaderType == 'vanilla') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cannot install to vanilla profile "${target.username}". Change loader type first.')),
      );
      return;
    }
    setState(() => _installing = true);
    try {
      final jarUrl = await _modrinth.getLatestVersionJarUrl(
        projectId: project.id,
        gameVersion: target.minecraftVersion,
        loader: target.loaderType,
      );
      final response = await _dio.get<List<int>>(
        jarUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final fileName = p.basename(Uri.parse(jarUrl).path);
      await ref.read(modManagerServiceProvider).addDownloadedModForGameDirectory(
            target.gameDirectory,
            fileName,
            response.data ?? const <int>[],
          );
      if (_selectedProfile?.username == target.username) {
        await _loadInstalledMods(target);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Installed ${project.title} to ${target.username}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Install failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<LauncherSettings?> _askTargetProfile() async {
    if (_profiles.isEmpty) return null;
    LauncherSettings selected = _selectedProfile ?? _profiles.first;
    return showDialog<LauncherSettings>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: const Text('Add To Which User'),
            content: DropdownButtonFormField<String>(
              value: selected.username,
              decoration: const InputDecoration(labelText: 'Target user'),
              items: _profiles
                  .map((p) => DropdownMenuItem<String>(
                        value: p.username,
                        child: Text('${p.username} (${p.minecraftVersion} | ${p.loaderType})'),
                      ))
                  .toList(growable: false),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  selected = _profiles.firstWhere((p) => p.username == value);
                });
              },
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.pop(context, selected), child: const Text('Install')),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _selectedProfile;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Mods', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _installing ? null : _addLocalMod,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Add Local Mod'),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _loadingProfiles
                        ? null
                        : () async {
                            await _loadProfiles();
                            if (_selectedProfile != null) {
                              await _loadInstalledMods(_selectedProfile!);
                            }
                          },
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loadingProfiles)
            const LinearProgressIndicator()
          else
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: profile?.username,
                    decoration: const InputDecoration(
                      labelText: 'Active profile',
                      prefixIcon: Icon(Icons.person_rounded),
                    ),
                    items: _profiles
                        .map((p) => DropdownMenuItem<String>(
                              value: p.username,
                              child: Text(
                                '${p.username} (${p.minecraftVersion} | ${p.loaderType})'
                                '${p.loaderType == 'vanilla' ? ' - no mod loader' : ''}',
                              ),
                            ))
                        .toList(growable: false),
                    onChanged: (value) async {
                      if (value == null) return;
                      final next = _profiles.firstWhere((p) => p.username == value);
                      setState(() {
                        _selectedProfile = next;
                        _searchResults = const <ModrinthProject>[];
                      });
                      await _loadInstalledMods(next);
                    },
                  ),
                ),
              ],
            ),
          const SizedBox(height: 14),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Discover On Modrinth', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (profile != null)
                  Text('Searching for ${profile.minecraftVersion} | ${profile.loaderType}'),
                if (profile != null && profile.loaderType == 'vanilla') ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Current profile is vanilla. Mods will not load in-game until you switch this user to Fabric/Forge/NeoForge/Quilt.',
                    style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          labelText: 'Search mods',
                          hintText: 'Sodium, Iris, Lithium...',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                        onSubmitted: (_) => _search(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: (_searching || profile == null) ? null : _search,
                      child: Text(_searching ? 'Searching...' : 'Search'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 240,
                  child: _searchResults.isEmpty
                      ? const Center(child: Text('Search to preview and install mods.'))
                      : ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _searchResults.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final mod = _searchResults[index];
                            return SizedBox(
                              width: 300,
                              child: GlassCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: mod.iconUrl == null || mod.iconUrl!.isEmpty
                                            ? Container(
                                                color: Colors.white12,
                                                child: const Center(child: Icon(Icons.extension_rounded, size: 42)),
                                              )
                                            : Image.network(
                                                mod.iconUrl!,
                                                width: double.infinity,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) => Container(
                                                  color: Colors.white12,
                                                  child: const Center(child: Icon(Icons.broken_image_rounded)),
                                                ),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(mod.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(
                                      mod.description ?? mod.slug,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: Colors.grey[400], fontSize: 12),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${mod.downloads ?? 0} downloads',
                                          style: TextStyle(color: Colors.grey[500], fontSize: 11),
                                        ),
                                        ElevatedButton(
                                          onPressed: _installing ? null : () => _installFromModrinth(mod),
                                          child: const Text('Install'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: GlassCard(
              child: _loadingMods
                  ? const Center(child: CircularProgressIndicator())
                  : _installedMods.isEmpty
                      ? const Center(child: Text('No mods installed for this profile yet.'))
                      : ListView.separated(
                          itemCount: _installedMods.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final mod = _installedMods[index];
                            return SwitchListTile(
                              value: mod.enabled,
                              onChanged: (_) => _toggleMod(mod),
                              title: Text(mod.fileName),
                              subtitle: Text(mod.enabled ? 'Enabled' : 'Disabled'),
                              secondary: const Icon(Icons.extension_rounded),
                            );
                          },
                        ),
            ),
          ),
          if (_status != null) ...[
            const SizedBox(height: 8),
            Text(_status!, style: const TextStyle(color: Colors.redAccent)),
          ],
        ],
      ),
    );
  }
}
