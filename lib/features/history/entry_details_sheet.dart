import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/time_ago.dart';
import '../../core/widgets/expressive.dart';
import '../../data/models/qr_entry.dart';
import '../../data/repositories/history_repository.dart';

Future<void> showEntryDetails(
  BuildContext context,
  QrEntry entry,
  HistoryRepository history,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _EntryDetailsSheet(entry: entry, history: history),
  );
}

class _EntryDetailsSheet extends StatefulWidget {
  const _EntryDetailsSheet({required this.entry, required this.history});

  final QrEntry entry;
  final HistoryRepository history;

  @override
  State<_EntryDetailsSheet> createState() => _EntryDetailsSheetState();
}

class _EntryDetailsSheetState extends State<_EntryDetailsSheet> {
  late QrEntry _entry = widget.entry;

  Uri? get _openable {
    final uri = Uri.tryParse(_entry.content);
    if (uri == null) return null;
    const schemes = {'http', 'https', 'mailto', 'tel', 'sms', 'geo'};
    return schemes.contains(uri.scheme) ? uri : null;
  }

  Future<void> _open() async {
    final uri = _openable;
    if (uri == null) return;
    final launcher = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launcher && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing on this device can open that link')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final openable = _openable;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _entry.label.isEmpty ? _entry.format : _entry.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                PillTag(label: _entry.format),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              timeAgo(_entry.createdAt),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: QrImageView(
                  data: _entry.content,
                  version: QrVersions.auto,
                  size: 150,
                  backgroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(16),
              ),
              child: SelectableText(
                _entry.content,
                style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _entry.content));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                  ),
                ),
                if (openable != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _open,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: _entry.favorite ? 'Remove favorite' : 'Favorite',
                  onPressed: () async {
                    await widget.history.toggleFavorite(_entry.id);
                    if (mounted) {
                      setState(() => _entry = _entry.copyWith(favorite: !_entry.favorite));
                    }
                  },
                  icon: Icon(_entry.favorite ? Icons.star_rounded : Icons.star_outline_rounded),
                ),
                const Spacer(),
                IconButton.filledTonal(
                  tooltip: 'Delete',
                  onPressed: () async {
                    await widget.history.remove(_entry.id);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
