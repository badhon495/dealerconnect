import 'package:dealerconnect/features/orders/presentation/new_order_controller.dart';
import 'package:dealerconnect/features/products/domain/product.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _emulsion = Product(
  sku: 'DC-EXT-001',
  name: 'MonsoonShield Exterior Emulsion 1L',
  unit: 'L',
  pricePaisa: 42000,
  qrPayload: 'DC-EXT-001',
);

const _putty = Product(
  sku: 'DC-PUT-005',
  name: 'SmoothFinish Wall Putty 5KG',
  unit: 'KG',
  pricePaisa: 24000,
  qrPayload: 'DC-PUT-005',
);

void main() {
  late ProviderContainer container;
  late ProviderSubscription<NewOrderState> subscription;

  setUp(() {
    container = ProviderContainer();
    // The cart is auto-disposed; keep it alive for the whole test.
    subscription = container.listen(newOrderControllerProvider, (_, _) {});
  });

  tearDown(() {
    subscription.close();
    container.dispose();
  });

  NewOrderController controller() =>
      container.read(newOrderControllerProvider.notifier);
  NewOrderState cart() => container.read(newOrderControllerProvider);

  test('addProduct adds a new line at quantity 1 with a priced total', () {
    controller().addProduct(_emulsion);

    expect(cart().lines, hasLength(1));
    final line = cart().lines.single;
    expect(line.sku, 'DC-EXT-001');
    expect(line.productName, 'MonsoonShield Exterior Emulsion 1L');
    expect(line.quantity, 1);
    expect(line.unitPricePaisa, 42000);
    expect(line.lineTotalPaisa, 42000);
    expect(cart().totalPaisa, 42000);
  });

  test('adding an existing SKU increments its quantity instead of a line', () {
    controller().addProduct(_emulsion);
    controller().addProduct(_emulsion);

    expect(cart().lines, hasLength(1));
    expect(cart().lines.single.quantity, 2);
    expect(cart().totalPaisa, 84000);
  });

  test('increment and decrement keep the line total in step, min 1', () {
    controller().addProduct(_emulsion);

    controller().increment('DC-EXT-001');
    expect(cart().lineFor('DC-EXT-001')?.quantity, 2);
    expect(cart().lineFor('DC-EXT-001')?.lineTotalPaisa, 84000);

    controller().decrement('DC-EXT-001');
    expect(cart().lineFor('DC-EXT-001')?.quantity, 1);

    controller().decrement('DC-EXT-001');
    expect(
      cart().lineFor('DC-EXT-001')?.quantity,
      1,
      reason: 'the stepper never goes below one',
    );
  });

  test('remove drops only that line and leaves the rest in order', () {
    controller().addProduct(_emulsion);
    controller().addProduct(_putty);

    controller().remove('DC-EXT-001');

    expect(cart().lines.map((line) => line.sku), ['DC-PUT-005']);
    expect(cart().totalPaisa, 24000);
  });

  test('total sums every line total across products', () {
    controller().addProduct(_emulsion);
    controller().addProduct(_emulsion);
    controller().addProduct(_putty);

    expect(cart().totalPaisa, 42000 * 2 + 24000);
  });

  test('unknown SKUs are ignored and clear empties the cart', () {
    controller().increment('missing');
    controller().decrement('missing');
    controller().remove('missing');
    expect(cart().isEmpty, isTrue);

    controller().addProduct(_putty);
    controller().clear();

    expect(cart().isEmpty, isTrue);
    expect(cart().totalPaisa, 0);
  });
}
