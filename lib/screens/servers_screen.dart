import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/app_providers.dart';
import '../models/server_entry.dart';
import '../services/server_ping_service.dart';
import '../widgets/glass_card.dart';

class ServersScreen extends ConsumerWidget {
  const ServersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(serversProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Servers', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
              ElevatedButton.icon(
                onPressed: () => _showAddServerDialog(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('Add Server'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: servers.when(
              data: (list) {
                if (list.isEmpty) {
                  return const Center(child: Text('No servers saved yet.'));
                }
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (context, index) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final server = list[index];
                    return _ServerCard(server: server);
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Failed to load servers: $e')),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddServerDialog(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final hostController = TextEditingController();
    final portController = TextEditingController(text: '25565');

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Server'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 10),
              TextField(controller: hostController, decoration: const InputDecoration(labelText: 'Host')),
              const SizedBox(height: 10),
              TextField(controller: portController, decoration: const InputDecoration(labelText: 'Port')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final name = nameController.text.trim();
                final host = hostController.text.trim();
                final port = int.tryParse(portController.text.trim()) ?? 25565;
                if (name.isEmpty || host.isEmpty) return;
                ref.read(serversProvider.notifier).addServer(
                      ServerEntry(name: name, host: host, port: port),
                    );
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}

class _ServerCard extends ConsumerStatefulWidget {
  const _ServerCard({required this.server});

  final ServerEntry server;

  @override
  ConsumerState<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends ConsumerState<_ServerCard> {
  final _pingService = ServerPingService();
  ServerPingResult? _pingResult;
  bool _pinging = true;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    setState(() => _pinging = true);
    final result = await _pingService.ping(widget.server.host, widget.server.port);
    if (mounted) {
      setState(() {
        _pingResult = result;
        _pinging = false;
      });
    }
  }

  Future<void> _launchAndJoin() async {
    final settings = ref.read(launcherSettingsProvider).valueOrNull;
    if (settings == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Launcher settings not loaded. Go to Settings first.')),
      );
      return;
    }

    if ((settings.javaPath ?? '').isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select or detect a Java path in Settings before joining.')),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(content: Text('Launching Minecraft to join ${widget.server.name}...')),
    );

    try {
      final jvmArgs = settings.customJvmArgs.trim().isEmpty
          ? const <String>[]
          : settings.customJvmArgs.trim().split(RegExp(r'\s+'));

      final process = await ref.read(launcherServiceProvider).launchOffline(
            username: settings.username ?? 'SwargamPlayer',
            javaPath: settings.javaPath!,
            gameDirectory: settings.gameDirectory,
            version: settings.minecraftVersion,
            ramMb: settings.maxRamMb,
            customJvmArgs: jvmArgs,
            serverAddress: widget.server.host,
            serverPort: widget.server.port,
          );

      final stdoutBuffer = StringBuffer();
      final stderrBuffer = StringBuffer();
      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (stdoutBuffer.length < 4000) {
          stdoutBuffer.writeln(line);
        }
      });
      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (stderrBuffer.length < 4000) {
          stderrBuffer.writeln(line);
        }
      });

      try {
        final earlyExitCode = await process.exitCode.timeout(const Duration(seconds: 3));
        await stdoutSub.cancel();
        await stderrSub.cancel();
        final stderrDetails = stderrBuffer.toString().trim();
        final stdoutDetails = stdoutBuffer.toString().trim();
        final details = stderrDetails.isNotEmpty ? stderrDetails : stdoutDetails;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              details.isEmpty
                  ? 'Minecraft closed immediately (code $earlyExitCode).'
                  : 'Minecraft failed to start (code $earlyExitCode). Check logs.',
            ),
          ),
        );
        return;
      } on TimeoutException {
        messenger.showSnackBar(
          const SnackBar(content: Text('Minecraft started.')),
        );
      }

      process.exitCode.then((_) {
        stdoutSub.cancel();
        stderrSub.cancel();
      });
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Launch failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = _pingResult?.online ?? false;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Online Indicator dot
              Container(
                margin: const EdgeInsets.only(top: 6, right: 12),
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _pinging
                      ? Colors.orange
                      : isOnline
                          ? const Color(0xFF27C1A8)
                          : Colors.redAccent,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          widget.server.name,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        if (widget.server.favorite)
                          const Icon(Icons.star, color: Colors.amber, size: 18),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.server.host}:${widget.server.port}',
                      style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => ref.read(serversProvider.notifier).toggleFavorite(widget.server),
                icon: Icon(widget.server.favorite ? Icons.star : Icons.star_outline),
                color: widget.server.favorite ? Colors.amber : Colors.grey,
              ),
              IconButton(
                onPressed: _refreshStatus,
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh status',
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_pinging)
            const LinearProgressIndicator()
          else if (_pingResult != null) ...[
            if (isOnline) ...[
              Text(
                _pingResult!.motd ?? 'No description provided.',
                style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Players: ${_pingResult!.playersOnline} / ${_pingResult!.playersMax}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    'Ping: ${_pingResult!.latencyMs}ms (${_pingResult!.version})',
                    style: TextStyle(fontSize: 12, color: Colors.grey[400]),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _launchAndJoin,
                icon: const Icon(Icons.play_arrow_rounded, color: Colors.black),
                label: const Text('Join Server'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 38),
                ),
              ),
            ] else ...[
              const Text(
                'Server is currently offline or unreachable.',
                style: TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
