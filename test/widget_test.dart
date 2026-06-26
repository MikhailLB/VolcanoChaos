import 'package:flutter_test/flutter_test.dart';

import 'package:volcano_chaos/main.dart';

void main() {
  testWidgets('App boots up', (WidgetTester tester) async {
    await tester.pumpWidget(const VolcanoChaosApp());
    expect(find.byType(VolcanoChaosApp), findsOneWidget);
  });
}
