import 'package:flutter/material.dart';

import '../../core/utils/time_ago.dart';
import '../../core/widgets/expressive.dart';
import '../../data/models/qr_entry.dart';
import '../../data/repositories/history_repository.dart';
import 'entry_details_sheet.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.history});

  final HistoryRepository history;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _search = TextEditingController();
  EntryKind? _kind;
  bool _favoritesOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.history,
          builder: (context, _) {
            var entries = widget.history.search(_search.text, kind: _kind);
            if (_favoritesOnly) entries = entries.where((e) => e.favorite).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text('History', style: theme.textTheme.displaySmall),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search codes',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _kind == null,
                        onSelected: (_) => setState(() => _kind = null),
                      ),
                      for (final kind in EntryKind.values)
                        FilterChip(
                          label: Text(switch (kind) {
                            EntryKind.created => 'Made',
                            EntryKind.scanned => 'Scanned',
                            EntryKind.fixed => 'Fixed',
                          }),
                          selected: _kind == kind,
                          onSelected: (_) => setState(() => _kind = kind),
                        ),
                      FilterChip(
                        avatar: Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: _favoritesOnly ? scheme.tertiary : scheme.onSurfaceVariant,
                        ),
                        label: const Text('Favorites'),
                        selected: _favoritesOnly,
                        onSelected: (_) => setState(() => _favoritesOnly = !_favoritesOnly),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeIn,
                    child: entries.isEmpty
                        ? EmptyState(
                            key: const ValueKey('empty'),
                            icon: Icons.history_rounded,
                            title: _search.text.isEmpty ? 'No history yet' : 'No matches',
                            message: _search.text.isEmpty
                                ? 'Codes you create, scan or repair show up here.'
                                : 'Try a different search or filter.',
                          )
                        : ListView.builder(
                            key: const ValueKey('list'),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Dismissible(
                                  key: ValueKey(entry.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 24),
                                    decoration: BoxDecoration(
                                      color: scheme.errorContainer,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
                                  ),
                                  onDismissed: (_) => widget.history.remove(entry.id),
                                  child: _HistoryTile(
                                    entry: entry,
                                    onTap: () => showEntryDetails(context, entry, widget.history),
                                    onFavorite: () => widget.history.toggleFavorite(entry.id),
                                  ),
                                ),
                              );
                            },
                          ),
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

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, required this.onTap, required this.onFavorite});

  final QrEntry entry;
  final VoidCallback onTap;
  final VoidCallback onFavorite;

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
                  '${entry.format} · ${timeAgo(entry.createdAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: entry.favorite ? 'Remove favorite' : 'Favorite',
            onPressed: onFavorite,
            icon: Icon(
              entry.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: entry.favorite ? scheme.tertiary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
