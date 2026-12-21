import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netpulse_app/core/app_preferences.dart';
import 'package:netpulse_app/main.dart';

void main() {
  testWidgets('NetPulse desktop shell renders title and overview',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWith(
            () => _FixedPrefs(const AppPreferences(locale: Locale('tr'))),
          ),
        ],
        child: const NetPulseApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('NetPulse'), findsOneWidget);
    expect(find.text('Genel Bakış'), findsWidgets);
  });
}

class _FixedPrefs extends AppPreferencesController {
  _FixedPrefs(this._init);
  final AppPreferences _init;
  @override
  AppPreferences build() => _init;
}
