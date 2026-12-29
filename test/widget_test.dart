// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digigurkha_app/main.dart';

void main() {
  testWidgets('Dashboard can arm and disarm', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const DigigurkhaApp());
    await tester.pumpAndSettle();

    expect(find.text('System disarmed'), findsOneWidget);

    await tester.tap(find.text('Arm system'));
    await tester.pumpAndSettle();

    expect(find.text('System armed'), findsOneWidget);
  });

  testWidgets('Sensor status is visible', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const DigigurkhaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sensors').last);
    await tester.pumpAndSettle();

    expect(find.text('Front door'), findsOneWidget);
    expect(find.text('Normal'), findsWidgets);
  });
}
