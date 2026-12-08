import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:weqr/app.dart';
import 'package:weqr/data/repositories/history_repository.dart';
import 'package:weqr/data/repositories/settings_repository.dart';

void main() {
  testWidgets('boots to home and navigates to create', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await SettingsRepository.load();
    final history = await HistoryRepository.load();

    await tester.pumpWidget(WeQrApp(settings: settings, history: history));
    await tester.pumpAndSettle();

    expect(find.text('WeQr'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.qr_code_2_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Create'), findsWidgets);
    expect(find.text('Text'), findsWidgets); // format chip on the create screen
  });
}
