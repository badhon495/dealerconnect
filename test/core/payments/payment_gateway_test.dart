import 'dart:math';

import 'package:dealerconnect/core/payments/payment_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Opens the wallet sheet from a host screen and returns its result.
  Future<PaymentResult> runPayment(
    WidgetTester tester, {
    required String wallet,
    required String pin,
  }) async {
    PaymentResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await MockPaymentGateway(
                    random: Random(7),
                  ).startPayment(
                    context,
                    amountPaisa: 125050,
                    dealerName: 'Rahman Paint House',
                  );
                },
                child: const Text('Pay'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();

    expect(find.text('Mobile wallet'), findsOneWidget);
    expect(find.text('Pay ৳1,250.50 to Rahman Paint House'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('wallet-number')), wallet);
    await tester.enterText(find.byKey(const Key('wallet-pin')), pin);
    await tester.tap(find.byKey(const Key('wallet-confirm')));
    await tester.pump();
    // The mock processes for one second before returning.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return result!;
  }

  testWidgets('a valid wallet number and PIN produce a success reference', (
    tester,
  ) async {
    final result = await runPayment(
      tester,
      wallet: '01712345678',
      pin: '1234',
    );

    expect(result, isA<PaymentSuccess>());
    expect(
      (result as PaymentSuccess).reference,
      matches(RegExp(r'^MW\d{8}$')),
    );
  });

  testWidgets('PIN 0000 fails with an insufficient balance message', (
    tester,
  ) async {
    final result = await runPayment(tester, wallet: '01712345678', pin: '0000');

    expect(result, isA<PaymentFailed>());
    expect((result as PaymentFailed).message, 'Insufficient wallet balance');
  });

  testWidgets('an invalid wallet number stays on the sheet with an error', (
    tester,
  ) async {
    PaymentResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await MockPaymentGateway().startPayment(
                    context,
                    amountPaisa: 100000,
                    dealerName: 'Mirpur Paint Palace',
                  );
                },
                child: const Text('Pay'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Pay'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('wallet-number')), '12345');
    await tester.enterText(find.byKey(const Key('wallet-pin')), '1234');
    await tester.tap(find.byKey(const Key('wallet-confirm')));
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(
      find.text('Enter an 11-digit wallet number starting with 01'),
      findsOneWidget,
    );

    // Cancel closes the sheet without a payment.
    await tester.tap(find.byKey(const Key('wallet-cancel')));
    await tester.pumpAndSettle();
    expect(result, isA<PaymentCancelled>());
  });
}
