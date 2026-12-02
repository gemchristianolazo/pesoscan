import 'package:flutter_test/flutter_test.dart';

import 'package:app/main.dart';

void main() {
  testWidgets('shows the PesoScan shell', (WidgetTester tester) async {
    await tester.pumpWidget(const PesoScanApp());
    expect(find.text('PesoScan'), findsOneWidget);
    expect(find.text('Smart Philippine Currency Detection'), findsOneWidget);
  });
}
