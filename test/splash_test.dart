import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musik_player/splash_page.dart';

void main() {
  testWidgets('splash tampil 5 detik lalu masuk aplikasi', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: SplashPage(next: Text('beranda'))));
    expect(find.text('BiRevAy Music Apps'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 4900));
    expect(find.text('beranda'), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('beranda'), findsOneWidget);
    expect(find.text('BiRevAy Music Apps'), findsNothing);
  });
}
