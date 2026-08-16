import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/ui/components/app_components.dart';

void main() {
  testWidgets('tombol loading menampilkan indikator dan tidak dapat ditekan', (
    tester,
  ) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppPillButton(
            label: 'Memproses...',
            loading: true,
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Memproses...'));
    await tester.pump();
    expect(pressed, isFalse);
  });

  testWidgets('error state menampilkan pesan dan menyediakan retry', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppErrorState(
            message: 'Data belum dapat dimuat.',
            onRetry: () => retried = true,
          ),
        ),
      ),
    );

    expect(find.text('Data belum dapat dimuat.'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    expect(retried, isTrue);
  });
}
