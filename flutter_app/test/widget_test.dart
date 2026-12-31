import 'package:flutter_test/flutter_test.dart';
import 'package:benchpass/main.dart';

void main() {
  testWidgets('BenchPassApp boots cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const BenchPassApp());
    expect(find.byType(BenchPassApp), findsOneWidget);
  });
}
