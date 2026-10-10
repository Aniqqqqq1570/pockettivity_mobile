
import 'package:flutter_test/flutter_test.dart';
import 'package:pockettivity_mobile/main.dart';

void main() {
  testWidgets('Pockettivity app starts', (WidgetTester tester) async {
    await tester.pumpWidget(const PockettivityApp());

    expect(find.text('Pockettivity'), findsOneWidget);
  });
}
