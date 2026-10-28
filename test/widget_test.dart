import 'package:flutter_test/flutter_test.dart';
import 'package:mowsla/app/app.dart';

void main() {
  testWidgets('Mowsla app opens with splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MowslaApp());

    expect(find.text('جاري التحميل...'), findsOneWidget);
    expect(find.text('تجربه نقل فاخره في انتظارك'), findsOneWidget);
  });
}
