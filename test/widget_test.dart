import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swargam_launcher/screens/splash_screen.dart';

void main() {
  testWidgets('SplashScreen renders brand icon and title', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: SplashScreen(),
        ),
      ),
    );

    // Pump one frame — don't pumpAndSettle to avoid infinite animation timers
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('SWARGAM'), findsOneWidget);
    expect(find.byIcon(Icons.sports_esports_rounded), findsOneWidget);
  });
}
