import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/money.dart';

/// Outcome of one payment attempt started through [PaymentGateway].
sealed class PaymentResult {
  const PaymentResult();
}

/// The wallet accepted the payment; [reference] is the provider's receipt id.
class PaymentSuccess extends PaymentResult {
  /// Creates a success carrying the wallet's transaction reference.
  const PaymentSuccess(this.reference);

  /// Wallet-side reference stored on the payment and sent to the ERP.
  final String reference;
}

/// The rep closed the payment sheet; nothing was charged and nothing is saved.
class PaymentCancelled extends PaymentResult {
  /// Creates a cancellation.
  const PaymentCancelled();
}

/// The payment did not complete; [message] is safe to show to the rep.
class PaymentFailed extends PaymentResult {
  /// Creates a failure with a human-readable reason.
  const PaymentFailed(this.message);

  /// Why the payment failed, e.g. an insufficient balance.
  final String message;
}

/// Boundary for taking money, so the demo wallet can be swapped for a real PSP.
///
/// The confirm step is part of [startPayment]: it returns only once the rep
/// has confirmed or dismissed the flow.
abstract class PaymentGateway {
  /// Starts and confirms a payment of [amountPaisa] for [dealerName].
  ///
  /// [context] hosts whatever UI the gateway needs (a sheet, or later a
  /// webview for a real checkout).
  Future<PaymentResult> startPayment(
    BuildContext context, {
    required int amountPaisa,
    required String dealerName,
  });
}

/// Demo wallet: a generic "Mobile wallet" sheet, no real brand or network.
///
/// It validates an 11-digit wallet number and a 4-digit PIN, pretends to
/// process for [processingDelay], and returns a random `MW########` reference.
/// PIN `0000` always fails so the failure path can be demonstrated.
class MockPaymentGateway implements PaymentGateway {
  /// Creates the mock; [random] is injectable so references are predictable
  /// in tests and [processingDelay] keeps widget tests fast if needed.
  MockPaymentGateway({
    Random? random,
    this.processingDelay = const Duration(seconds: 1),
  }) : _random = random ?? Random();

  final Random _random;

  /// How long the sheet shows its processing spinner.
  final Duration processingDelay;

  @override
  Future<PaymentResult> startPayment(
    BuildContext context, {
    required int amountPaisa,
    required String dealerName,
  }) async {
    final result = await showModalBottomSheet<PaymentResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _WalletSheet(
        amountPaisa: amountPaisa,
        dealerName: dealerName,
        random: _random,
        processingDelay: processingDelay,
      ),
    );
    // A barrier tap or back gesture returns null: treat it as cancelled.
    return result ?? const PaymentCancelled();
  }
}

/// The app's [PaymentGateway]; tests override it with a scripted fake.
final paymentGatewayProvider = Provider<PaymentGateway>(
  (ref) => MockPaymentGateway(),
);

/// Form that stands in for a wallet app's confirm screen.
class _WalletSheet extends StatefulWidget {
  const _WalletSheet({
    required this.amountPaisa,
    required this.dealerName,
    required this.random,
    required this.processingDelay,
  });

  final int amountPaisa;
  final String dealerName;
  final Random random;
  final Duration processingDelay;

  @override
  State<_WalletSheet> createState() => _WalletSheetState();
}

class _WalletSheetState extends State<_WalletSheet> {
  final TextEditingController _walletController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  String? _error;
  bool _processing = false;

  @override
  void dispose() {
    _walletController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_processing) {
      return;
    }
    final wallet = _walletController.text.trim();
    final pin = _pinController.text.trim();
    if (!RegExp(r'^01\d{9}$').hasMatch(wallet)) {
      setState(() => _error = 'Enter an 11-digit wallet number starting with 01');
      return;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      setState(() => _error = 'Enter your 4-digit PIN');
      return;
    }

    setState(() {
      _error = null;
      _processing = true;
    });
    await Future<void>.delayed(widget.processingDelay);
    if (!mounted) {
      return;
    }
    if (pin == '0000') {
      Navigator.of(context).pop(
        const PaymentFailed('Insufficient wallet balance'),
      );
      return;
    }
    Navigator.of(context).pop(PaymentSuccess('MW${_eightDigits(widget.random)}'));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      // Keep the fields above the keyboard on a phone.
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Mobile wallet', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Pay ${formatPaisa(widget.amountPaisa)} to ${widget.dealerName}',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('wallet-number'),
              controller: _walletController,
              enabled: !_processing,
              keyboardType: TextInputType.phone,
              maxLength: 11,
              decoration: const InputDecoration(
                labelText: 'Wallet number',
                hintText: '01XXXXXXXXX',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('wallet-pin'),
              controller: _pinController,
              enabled: !_processing,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(
                labelText: 'PIN',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              onSubmitted: (_) => _confirm(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('wallet-cancel'),
                    onPressed: _processing
                        ? null
                        : () => Navigator.of(
                            context,
                          ).pop(const PaymentCancelled()),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('wallet-confirm'),
                    onPressed: _processing ? null : _confirm,
                    child: _processing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Confirm'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Demo wallet — no real money moves.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Eight random decimal digits for the mock wallet reference.
String _eightDigits(Random random) {
  final buffer = StringBuffer();
  for (var i = 0; i < 8; i++) {
    buffer.write(random.nextInt(10));
  }
  return buffer.toString();
}
