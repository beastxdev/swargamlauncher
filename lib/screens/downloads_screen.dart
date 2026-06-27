import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/state/app_providers.dart';
import '../widgets/glass_card.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadState = ref.watch(downloadStateProvider);
    final settingsAsync = ref.watch(launcherSettingsProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: ListView(
        children: [
          const Text('Downloads', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
          const SizedBox(height: 18),
          settingsAsync.when(
            data: (settings) {
              return GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Minecraft Version: ${settings.minecraftVersion}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Directory: ${settings.gameDirectory}',
                      style: TextStyle(fontSize: 13, color: Colors.grey[400]),
                    ),
                    const SizedBox(height: 16),
                    if (downloadState.isDownloading || downloadState.phase == 'Completed') ...[
                      LinearProgressIndicator(value: downloadState.phase == 'Completed' ? 1.0 : downloadState.progress),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Phase: ${downloadState.phase}',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF27C1A8)),
                          ),
                          Text('${(downloadState.progress * 100).toStringAsFixed(1)}%'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        downloadState.currentFile,
                        style: const TextStyle(fontSize: 12, overflow: TextOverflow.ellipsis),
                        maxLines: 1,
                      ),
                    ] else ...[
                      const Text('Ready to download version manifest, client jar, libraries, and assets.'),
                    ],
                    if (downloadState.error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Error: ${downloadState.error}',
                        style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: downloadState.isDownloading
                          ? null
                          : () {
                              ref.read(downloadStateProvider.notifier).startDownload(
                                    settings.gameDirectory,
                                    settings.minecraftVersion,
                                  );
                            },
                      child: Text(downloadState.isDownloading ? 'Downloading...' : 'Start Download'),
                    ),
                  ],
                ),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Failed to load settings: $err')),
          ),
        ],
      ),
    );
  }
}
