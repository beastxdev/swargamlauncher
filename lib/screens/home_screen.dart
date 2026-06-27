import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/state/app_providers.dart';
import '../models/launcher_settings.dart';
import '../widgets/app_sidebar.dart';
import 'downloads_screen.dart';
import 'mods_screen.dart';
import 'servers_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.username});

  final String username;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _LauncherDashboard(
        username: widget.username,
        onOpenPage: (index) => setState(() => _index = index),
      ),
      const DownloadsScreen(),
      const ServersScreen(),
      const ModsScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: Row(
        children: [
          AppSidebar(selectedIndex: _index, onSelected: (value) => setState(() => _index = value)),
          Expanded(child: pages[_index]),
        ],
      ),
    );
  }
}

class _LauncherDashboard extends ConsumerStatefulWidget {
  const _LauncherDashboard({
    required this.username,
    required this.onOpenPage,
  });

  final String username;
  final ValueChanged<int> onOpenPage;

  @override
  ConsumerState<_LauncherDashboard> createState() => _LauncherDashboardState();
}

class _LauncherDashboardState extends ConsumerState<_LauncherDashboard> {
  bool _isLaunchingAny = false;
  String? _status;
  String? _selectedProfileName;
  late Future<List<LauncherSettings>> _profilesFuture;
  ProviderSubscription<AsyncValue<LauncherSettings>>? _settingsSub;

  @override
  void initState() {
    super.initState();
    _profilesFuture = _loadProfiles();
    _settingsSub = ref.listenManual<AsyncValue<LauncherSettings>>(launcherSettingsProvider, (_, _) {
      if (!mounted) return;
      setState(() => _profilesFuture = _loadProfiles());
    });
  }

  @override
  void dispose() {
    _settingsSub?.close();
    super.dispose();
  }

  Future<List<LauncherSettings>> _loadProfiles() {
    return ref.read(launcherSettingsServiceProvider).readAllUserProfiles();
  }

  Future<void> _openGameFolder(String gameDirectory) async {
    try {
      if (Platform.isWindows) {
        await Process.start('explorer', <String>[gameDirectory], runInShell: false);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[gameDirectory], runInShell: false);
      } else {
        await Process.start('xdg-open', <String>[gameDirectory], runInShell: false);
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Unable to open folder: $e');
    }
  }

  Future<void> _launchFor(LauncherSettings settings) async {
    final globalJavaPath = await ref.read(launcherSettingsServiceProvider).readGlobalJavaPath();
    if ((globalJavaPath ?? '').isEmpty) {
      setState(() => _status = 'Set global Java path in Settings before launching.');
      widget.onOpenPage(4);
      return;
    }
    final javaPath = globalJavaPath!;
    if (!File(javaPath).existsSync()) {
      setState(() => _status = 'Global Java path is invalid. Update it in Settings.');
      widget.onOpenPage(4);
      return;
    }

    final clientJar = File(p.join(settings.gameDirectory, 'versions', settings.minecraftVersion, '${settings.minecraftVersion}.jar'));
    if (!clientJar.existsSync()) {
      setState(() => _status = 'Game files not found. Download version ${settings.minecraftVersion} first.');
      widget.onOpenPage(1);
      return;
    }

    setState(() {
      _isLaunchingAny = true;
      _status = 'Starting Swargam Java ${settings.minecraftVersion}...';
    });

    try {
      final jvmArgs = settings.customJvmArgs.trim().isEmpty
          ? const <String>[]
          : settings.customJvmArgs.trim().split(RegExp(r'\s+'));
      final launchUsername = (settings.username ?? widget.username).trim().isEmpty
          ? widget.username
          : (settings.username ?? widget.username).trim();
      final process = await ref.read(launcherServiceProvider).launchOffline(
            username: launchUsername,
            javaPath: javaPath,
            gameDirectory: settings.gameDirectory,
            version: settings.minecraftVersion,
            ramMb: settings.maxRamMb,
            customJvmArgs: jvmArgs,
          );

      final stdoutBuffer = StringBuffer();
      final stderrBuffer = StringBuffer();
      final stdoutSub = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        if (stdoutBuffer.length < 4000) stdoutBuffer.writeln(line);
      });
      final stderrSub = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        if (stderrBuffer.length < 4000) stderrBuffer.writeln(line);
      });

      try {
        final earlyExitCode = await process.exitCode.timeout(const Duration(seconds: 3));
        await stdoutSub.cancel();
        await stderrSub.cancel();
        final stderrDetails = stderrBuffer.toString().trim();
        final stdoutDetails = stdoutBuffer.toString().trim();
        final details = stderrDetails.isNotEmpty ? stderrDetails : stdoutDetails;
        setState(() {
          _status = details.isEmpty
              ? 'Minecraft closed immediately (code $earlyExitCode).'
              : 'Minecraft failed to start (code $earlyExitCode): $details';
          _isLaunchingAny = false;
        });
        return;
      } on TimeoutException {
        // Still running after startup window.
      }

      setState(() => _status = 'Minecraft is running...');
      process.exitCode.then((code) {
        stdoutSub.cancel();
        stderrSub.cancel();
        if (mounted) {
          setState(() {
            _status = 'Minecraft exited (code $code)';
            _isLaunchingAny = false;
          });
        }
      });
    } catch (e) {
      setState(() {
        _status = 'Launch failed: $e';
        _isLaunchingAny = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<LauncherSettings>>(
      future: _profilesFuture,
      builder: (context, snapshot) {
        final profiles = snapshot.data ?? const <LauncherSettings>[];
        final selectedProfile = _selectedProfile(profiles);
        final hasGameFiles = selectedProfile == null
            ? false
            : File(p.join(selectedProfile.gameDirectory, 'versions', selectedProfile.minecraftVersion, '${selectedProfile.minecraftVersion}.jar')).existsSync();

        return Column(
          children: [
            _TopLauncherHeader(
              isLoading: snapshot.connectionState != ConnectionState.done,
              isLaunching: _isLaunchingAny,
              profiles: profiles,
              selectedProfile: selectedProfile,
              onProfileChanged: (name) => setState(() => _selectedProfileName = name),
              onPlay: selectedProfile == null || _isLaunchingAny ? null : () => _launchFor(selectedProfile),
              onOpenFolder: selectedProfile == null ? null : () => _openGameFolder(selectedProfile.gameDirectory),
              onRefresh: () => setState(() => _profilesFuture = _loadProfiles()),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_status != null) ...[
                      _StatusStrip(text: _status!, isBusy: _isLaunchingAny),
                      const SizedBox(height: 16),
                    ],
                    _HeroPanel(
                      profile: selectedProfile,
                      hasGameFiles: hasGameFiles,
                      onDownload: () => widget.onOpenPage(1),
                      onSettings: () => widget.onOpenPage(4),
                    ),
                    const SizedBox(height: 16),
                    _FeatureGrid(
                      profile: selectedProfile,
                      hasGameFiles: hasGameFiles,
                      onOpenDownloads: () => widget.onOpenPage(1),
                      onOpenServers: () => widget.onOpenPage(2),
                      onOpenMods: () => widget.onOpenPage(3),
                      onOpenSettings: () => widget.onOpenPage(4),
                    ),
                    const SizedBox(height: 16),
                    _NewsStrip(),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  LauncherSettings? _selectedProfile(List<LauncherSettings> profiles) {
    if (profiles.isEmpty) return null;
    final selectedName = _selectedProfileName;
    if (selectedName == null) return profiles.first;
    for (final profile in profiles) {
      if (profile.username == selectedName) return profile;
    }
    return profiles.first;
  }
}

class _TopLauncherHeader extends StatelessWidget {
  const _TopLauncherHeader({
    required this.isLoading,
    required this.isLaunching,
    required this.profiles,
    required this.selectedProfile,
    required this.onProfileChanged,
    required this.onPlay,
    required this.onOpenFolder,
    required this.onRefresh,
  });

  final bool isLoading;
  final bool isLaunching;
  final List<LauncherSettings> profiles;
  final LauncherSettings? selectedProfile;
  final ValueChanged<String?> onProfileChanged;
  final VoidCallback? onPlay;
  final VoidCallback? onOpenFolder;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 98,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFF121212),
        border: Border(bottom: BorderSide(color: Color(0xFF242424))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<String>(
              initialValue: selectedProfile?.username,
              decoration: const InputDecoration(
                labelText: 'Profile',
                prefixIcon: Icon(Icons.person_rounded),
              ),
              items: profiles
                  .map((profile) => DropdownMenuItem<String>(
                        value: profile.username,
                        child: Text(profile.username ?? 'Player'),
                      ))
                  .toList(growable: false),
              onChanged: profiles.isEmpty ? null : onProfileChanged,
            ),
          ),
          const SizedBox(width: 12),
          _SquareIconButton(icon: Icons.refresh_rounded, tooltip: 'Refresh profiles', onPressed: onRefresh),
          const SizedBox(width: 8),
          _SquareIconButton(icon: Icons.folder_open_rounded, tooltip: 'Open game folder', onPressed: onOpenFolder),
          const Spacer(),
          SizedBox(
            width: 190,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: onPlay,
              icon: const Icon(Icons.play_arrow_rounded, color: Colors.black),
              label: Text(isLoading ? 'LOADING' : (isLaunching ? 'STARTING' : 'PLAY')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF38D66B),
                foregroundColor: Colors.black,
                disabledBackgroundColor: const Color(0xFF2F5A3A),
                disabledForegroundColor: Colors.black54,
                elevation: 0,
                shape: const RoundedRectangleBorder(),
                textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 0),
              ),
            ),
          ),
          const Spacer(),
          _VersionBadge(profile: selectedProfile),
        ],
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({
    required this.profile,
    required this.hasGameFiles,
    required this.onDownload,
    required this.onSettings,
  });

  final LauncherSettings? profile;
  final bool hasGameFiles;
  final VoidCallback onDownload;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final activeProfile = profile;
    return AspectRatio(
      aspectRatio: 16 / 6.4,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _LauncherImage(path: 'assets/images/launcher/hero.png'),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xDD000000), Color(0x22000000)],
              ),
            ),
          ),
          Positioned(
            left: 28,
            right: 28,
            bottom: 26,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Swargam Java Edition',
                        style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 0),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        activeProfile == null
                            ? 'Create a profile in Settings to start playing.'
                            : '${activeProfile.minecraftVersion} | ${activeProfile.loaderType} | ${activeProfile.maxRamMb} MB RAM',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, height: 1.35, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    onPressed: hasGameFiles ? onSettings : onDownload,
                    icon: Icon(hasGameFiles ? Icons.settings_rounded : Icons.download_rounded, size: 18),
                    label: Text(hasGameFiles ? 'Edit Profile' : 'Download Files'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({
    required this.profile,
    required this.hasGameFiles,
    required this.onOpenDownloads,
    required this.onOpenServers,
    required this.onOpenMods,
    required this.onOpenSettings,
  });

  final LauncherSettings? profile;
  final bool hasGameFiles;
  final VoidCallback onOpenDownloads;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenMods;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _LauncherActionCard(
        icon: Icons.download_rounded,
        title: hasGameFiles ? 'Game Files Ready' : 'Install Game Files',
        body: hasGameFiles ? 'Client jar found for this profile.' : 'Download Minecraft libraries, assets, and client jar.',
        action: hasGameFiles ? 'Open Downloads' : 'Download',
        imagePath: 'assets/images/launcher/downloads.png',
        onTap: onOpenDownloads,
      ),
      _LauncherActionCard(
        icon: Icons.dns_rounded,
        title: 'Servers',
        body: 'Save servers, ping status, favorite worlds, and join directly.',
        action: 'Open Servers',
        imagePath: 'assets/images/launcher/servers.png',
        onTap: onOpenServers,
      ),
      _LauncherActionCard(
        icon: Icons.extension_rounded,
        title: 'Mods',
        body: 'Install local jars, browse Modrinth, and enable or disable mods.',
        action: 'Manage Mods',
        imagePath: 'assets/images/launcher/mods.png',
        onTap: onOpenMods,
      ),
      _LauncherActionCard(
        icon: Icons.settings_rounded,
        title: 'Settings',
        body: profile == null ? 'Create your player profile.' : 'Java, RAM, loader, version, and game directory.',
        action: 'Open Settings',
        imagePath: 'assets/images/launcher/settings.png',
        onTap: onOpenSettings,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth < 980;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: twoColumns ? 2 : 4,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: twoColumns ? 1.65 : 1.1,
          ),
          itemBuilder: (context, index) => cards[index],
        );
      },
    );
  }
}

class _LauncherActionCard extends StatelessWidget {
  const _LauncherActionCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.imagePath,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final String imagePath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF171717),
          border: Border.all(color: const Color(0xFF292929)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _LauncherImage(path: imagePath)),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 18, color: const Color(0xFF38D66B)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, height: 1.25, fontSize: 12)),
                  const SizedBox(height: 10),
                  Text(action, style: const TextStyle(color: Color(0xFF38D66B), fontWeight: FontWeight.w900, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewsStrip extends StatelessWidget {
  const _NewsStrip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        border: Border.all(color: const Color(0xFF292929)),
      ),
      child: const Row(
        children: [
          Icon(Icons.campaign_rounded, color: Color(0xFF38D66B)),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'News images are loaded from assets/images/launcher/. Replace the temp PNG files there with your final photos using the same names.',
              style: TextStyle(color: Colors.white70, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge({required this.profile});

  final LauncherSettings? profile;

  @override
  Widget build(BuildContext context) {
    final activeProfile = profile;
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        border: Border.all(color: const Color(0xFF2B2B2B)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.layers_rounded, size: 17, color: Color(0xFF38D66B)),
          const SizedBox(width: 8),
          Text(
            activeProfile == null ? 'No profile' : 'Swargam Java ${activeProfile.minecraftVersion}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _LauncherImage extends StatelessWidget {
  const _LauncherImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      path,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (context, error, stackTrace) => const CustomPaint(
        painter: _PixelFallbackPainter(),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 42,
        height: 42,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: Colors.white70,
            disabledForegroundColor: Colors.white24,
            side: const BorderSide(color: Color(0xFF2B2B2B)),
            shape: const RoundedRectangleBorder(),
          ),
          child: Icon(icon, size: 19),
        ),
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({required this.text, required this.isBusy});

  final String text;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF171717),
        border: Border.all(color: isBusy ? const Color(0xFF38D66B) : const Color(0xFF2B2B2B)),
      ),
      child: Row(
        children: [
          Icon(isBusy ? Icons.play_arrow_rounded : Icons.info_outline_rounded, color: const Color(0xFF38D66B), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 13))),
        ],
      ),
    );
  }
}

class _PixelFallbackPainter extends CustomPainter {
  const _PixelFallbackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sky = Paint()..color = const Color(0xFF202936);
    final mountain = Paint()..color = const Color(0xFF2B332C);
    final grass = Paint()..color = const Color(0xFF2D5A31);
    final dirt = Paint()..color = const Color(0xFF55402A);
    final accent = Paint()..color = const Color(0xFF38D66B);

    canvas.drawRect(Offset.zero & size, sky);
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height * .58)
        ..lineTo(size.width * .2, size.height * .28)
        ..lineTo(size.width * .42, size.height * .58)
        ..lineTo(size.width * .62, size.height * .24)
        ..lineTo(size.width, size.height * .58)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      mountain,
    );
    canvas.drawRect(Rect.fromLTWH(0, size.height * .66, size.width, size.height * .2), grass);
    canvas.drawRect(Rect.fromLTWH(0, size.height * .86, size.width, size.height * .14), dirt);
    canvas.drawRect(Rect.fromLTWH(size.width * .12, size.height * .72, size.width * .1, size.height * .08), accent);
    canvas.drawRect(Rect.fromLTWH(size.width * .68, size.height * .7, size.width * .16, size.height * .08), accent);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
