import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medsync/main.dart';

void main() {
  testWidgets('App launches to home debug screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MedSyncApp()),
    );
    await tester.pumpAndSettle();

    expect(find.text('/home'), findsWidgets);
    expect(find.text('Debug Navigation'), findsOneWidget);
    expect(find.text('Go to /login'), findsOneWidget);
  });
}
