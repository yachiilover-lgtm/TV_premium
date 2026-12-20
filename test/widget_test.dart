import 'package:flutter_test/flutter_test.dart';
import 'package:tv_premium/main.dart';

void main() {
  testWidgets('TV Premium home screen builds', (tester) async {
    await tester.pumpWidget(const TVPremium());

    expect(find.text('▶ TV PREMIUM'), findsOneWidget);
    expect(find.text('EXPLORE CATEGORIES'), findsOneWidget);
  });
}
