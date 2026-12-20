import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../products/domain/product.dart';
import '../domain/order.dart';

/// Immutable cart for the new-order screen.
class NewOrderState {
  /// Creates a cart; an empty list means the rep has not added anything yet.
  const NewOrderState({this.lines = const <OrderLine>[]});

  /// One line per product, in the order the rep added them.
  final List<OrderLine> lines;

  /// Sum of the line totals in paisa; drives the live total and credit check.
  int get totalPaisa =>
      lines.fold(0, (total, line) => total + line.lineTotalPaisa);

  /// Whether the rep can submit; an order needs at least one line.
  bool get isEmpty => lines.isEmpty;

  /// The line for [sku], or `null` when that product is not in the cart.
  OrderLine? lineFor(String sku) {
    for (final line in lines) {
      if (line.sku == sku) {
        return line;
      }
    }
    return null;
  }
}

/// Cart state for one new order.
///
/// Kept out of the screen so the quantity rules (one line per SKU, minimum
/// quantity 1, total from line totals) are unit-tested without a widget tree.
class NewOrderController extends Notifier<NewOrderState> {
  @override
  NewOrderState build() => const NewOrderState();

  /// Adds [product] at quantity 1, or bumps the quantity when its SKU is
  /// already in the cart.
  void addProduct(Product product) {
    if (state.lineFor(product.sku) != null) {
      increment(product.sku);
      return;
    }
    state = NewOrderState(
      lines: [...state.lines, _lineFor(product, quantity: 1)],
    );
  }

  /// Adds one unit to an existing line; unknown SKUs are ignored.
  void increment(String sku) {
    final line = state.lineFor(sku);
    if (line == null) {
      return;
    }
    _replaceQuantity(line, line.quantity + 1);
  }

  /// Removes one unit, stopping at 1; removing the line is [remove]'s job.
  void decrement(String sku) {
    final line = state.lineFor(sku);
    if (line == null || line.quantity <= 1) {
      return;
    }
    _replaceQuantity(line, line.quantity - 1);
  }

  /// Drops the line for [sku]; unknown SKUs are ignored.
  void remove(String sku) {
    if (state.lineFor(sku) == null) {
      return;
    }
    state = NewOrderState(
      lines: [
        for (final line in state.lines)
          if (line.sku != sku) line,
      ],
    );
  }

  /// Empties the cart; called once the order has been saved.
  void clear() {
    state = const NewOrderState();
  }

  /// Replaces the cart with [lines]; used by "Edit & resubmit" to start from
  /// the rejected order instead of an empty cart.
  void loadLines(List<OrderLine> lines) {
    state = NewOrderState(lines: List<OrderLine>.unmodifiable(lines));
  }

  void _replaceQuantity(OrderLine line, int quantity) {
    state = NewOrderState(
      lines: [
        for (final current in state.lines)
          if (current.sku == line.sku)
            OrderLine(
              sku: current.sku,
              productName: current.productName,
              quantity: quantity,
              unitPricePaisa: current.unitPricePaisa,
              lineTotalPaisa: current.unitPricePaisa * quantity,
            )
          else
            current,
      ],
    );
  }

  OrderLine _lineFor(Product product, {required int quantity}) {
    return OrderLine(
      sku: product.sku,
      productName: product.name,
      quantity: quantity,
      unitPricePaisa: product.pricePaisa,
      lineTotalPaisa: product.pricePaisa * quantity,
    );
  }
}

/// The cart for the order currently being built; disposed with the screen.
final newOrderControllerProvider =
    NotifierProvider<NewOrderController, NewOrderState>(
      NewOrderController.new,
      isAutoDispose: true,
    );
