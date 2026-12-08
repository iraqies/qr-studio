import 'package:flutter/material.dart';

import '../../core/utils/time_ago.dart';
import '../../core/widgets/expressive.dart';
import '../../data/models/qr_entry.dart';
import '../../data/repositories/history_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.history,
    required this.settings,
    required this.onNavigate,
  });

  final HistoryRepository history;
  final SettingsRepository settings;
  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: history,
          builder: (context, _) {
            final recent = history.entries.take(3).toList();
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('QR Studio', style: theme.textTheme.displaySmall),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Settings',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(settings: settings),
                        ),
                      ),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                StaggeredAppear(
                  index: 0,
                  child: GradientHero(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.qr_code_2_rounded, size: 44, color: scheme.onPrimaryContainer),
                        const SizedBox(height: 12),
                        Text(
                          'Every code,\none place.',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                            height: 1.05,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Create, scan, repair and keep your QR codes.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            FilledButton.icon(
                              onPressed: () => onNavigate(2),
                              icon: const Icon(Icons.qr_code_scanner_rounded),
                              label: const Text('Scan'),
                            ),
                            const SizedBox(width: 12),
                            FilledButton.tonalIcon(
                              onPressed: () => onNavigate(1),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Create'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                StaggeredAppear(
                  index: 1,
                  child: Row(
                    children: [
                      Expanded(
                        child: _ActionTile(
                          icon: Icons.healing_rounded,
                          title: 'Fix a code',
                          subtitle: 'Remove seams live',
                          color: scheme.tertiaryContainer,
                          onColor: scheme.onTertiaryContainer,
                          onTap: () => onNavigate(3),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ActionTile(
                          icon: Icons.history_rounded,
                          title: 'History',
                          subtitle: '${history.entries.length} saved',
                          color: scheme.secondaryContainer,
                          onColor: scheme.onSecondaryContainer,
                          onTap: () => onNavigate(4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Recent',
                  trailing: recent.isEmpty
                      ? null
                      : TextButton(onPressed: () => onNavigate(4), child: const Text('See all')),
                ),
                if (recent.isEmpty)
                  StaggeredAppear(
                    index: 2,
                    child: ExpressiveCard(
                      child: Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: scheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Nothing here yet - create or scan your first code.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < recent.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StaggeredAppear(
                        index: 2 + i,
                        child: _RecentTile(entry: recent[i], onTap: () => onNavigate(4)),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExpressiveCard(
      color: color,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: onColor, size: 30),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: onColor,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: onColor.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.entry, required this.onTap});

  final QrEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final icon = switch (entry.kind) {
      EntryKind.created => Icons.qr_code_2_rounded,
      EntryKind.scanned => Icons.qr_code_scanner_rounded,
      EntryKind.fixed => Icons.healing_rounded,
    };
    return ExpressiveCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      radius: 20,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 22, color: scheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.label.isEmpty ? entry.content : entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.format} Â· ${timeAgo(entry.createdAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (entry.favorite)
            Icon(Icons.star_rounded, size: 18, color: scheme.tertiary),
        ],
      ),
    );
  }
}
