import 'package:dealerconnect/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App renders smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const DealerConnectApp());
    expect(find.text('DealerConnect'), findsOneWidget);
  });
}
