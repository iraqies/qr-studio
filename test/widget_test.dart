import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_studio/app.dart';
import 'package:qr_studio/data/repositories/history_repository.dart';
import 'package:qr_studio/data/repositories/settings_repository.dart';

void main() {
  testWidgets('boots to home and navigates to create', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsRepository.load();
    final history = await HistoryRepository.load();

    await tester.pumpWidget(QrStudioApp(settings: settings, history: history));
    await tester.pumpAndSettle();

    expect(find.text('QR Studio'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.qr_code_2_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Create'), findsWidgets);
    expect(find.text('Text'), findsWidgets); // format chip on the create screen
  });
}
