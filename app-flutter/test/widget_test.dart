import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:netpulse_app/main.dart';

void main() {
  testWidgets('NetPulse desktop shell renders title and overview',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: NetPulseApp()));
    await tester.pumpAndSettle();
    expect(find.text('NetPulse'), findsOneWidget);
    expect(find.text('Genel Bakış'), findsWidgets);
  });
}
