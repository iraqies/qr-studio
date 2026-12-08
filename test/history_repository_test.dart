import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_studio/data/models/qr_entry.dart';
import 'package:qr_studio/data/repositories/history_repository.dart';

QrEntry entry(String id, {DateTime? at}) => QrEntry(
      id: id,
      kind: EntryKind.created,
      format: 'Text',
      content: 'content $id',
      label: 'label $id',
      createdAt: at ?? DateTime(2026, 1, 1),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('adds entries newest first and persists them', () async {
    final repo = await HistoryRepository.load();
    await repo.add(entry('a'));
    await repo.add(entry('b', at: DateTime(2026, 2, 1)));

    expect(repo.entries.map((e) => e.id), ['b', 'a']);

    final reloaded = await HistoryRepository.load();
    expect(reloaded.entries.map((e) => e.id), ['b', 'a']);
    expect(reloaded.entries.first.content, 'content b');
  });

  test('toggles favorites and deletes', () async {
    final repo = await HistoryRepository.load();
    await repo.add(entry('a'));
    await repo.toggleFavorite('a');
    expect(repo.favorites.single.id, 'a');

    await repo.remove('a');
    expect(repo.entries, isEmpty);
    final reloaded = await HistoryRepository.load();
    expect(reloaded.entries, isEmpty);
  });

  test('searches labels and content, filters by kind', () async {
    final repo = await HistoryRepository.load();
    await repo.add(entry('a'));
    await repo.add(QrEntry(
      id: 'scan',
      kind: EntryKind.scanned,
      format: 'Scanned',
      content: 'https://qrstudio.app',
      label: 'qrstudio.app',
      createdAt: DateTime(2026, 3, 1),
    ));

    expect(repo.search('qrstudio').single.id, 'scan');
    expect(repo.search('content').single.id, 'a');
    expect(repo.search('', kind: EntryKind.scanned).single.id, 'scan');
  });
}
