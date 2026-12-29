import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/erp/api_exception.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../data/product_repository_impl.dart';
import '../domain/product.dart';

/// Products matching the search text; a new stream starts when the query changes.
final productListProvider = StreamProvider.family<List<Product>, String>(
  (ref, query) =>
      ref.watch(productRepositoryProvider).watchProducts(query: query),
  isAutoDispose: true,
);

/// Opens the product catalogue as a bottom sheet and resolves to the chosen
/// product, or `null` when the rep dismisses it.
Future<Product?> showProductPicker(BuildContext context) {
  return showModalBottomSheet<Product>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => const ProductPicker(),
  );
}

/// Searchable product list used by the order screen.
///
/// Reads only the local database, so it works offline; the refresh button
/// pulls the catalogue when the network allows.
class ProductPicker extends ConsumerStatefulWidget {
  /// Creates the picker; normally shown through [showProductPicker].
  const ProductPicker({super.key});

  @override
  ConsumerState<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends ConsumerState<ProductPicker> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _refreshing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }
    setState(() => _refreshing = true);
    try {
      await ref.read(productRepositoryProvider).pullFromErp();
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = error is NetworkException
          ? 'Offline — showing saved data'
          : 'Could not refresh — showing saved data';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final products = ref.watch(productListProvider(_query));
    final height = MediaQuery.sizeOf(context).height * 0.85;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Choose product',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  key: const Key('product-picker-refresh'),
                  tooltip: 'Refresh catalogue',
                  onPressed: _refreshing ? null : _refresh,
                  icon: _refreshing
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              key: const Key('product-picker-search'),
              controller: _searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                hintText: 'Search by product name or SKU',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildBody(products)),
        ],
      ),
    );
  }

  Widget _buildBody(AsyncValue<List<Product>> products) {
    final list = products.value;
    if (list == null) {
      if (products.hasError) {
        return ErrorRetryView(
          message: 'Could not load products from this device.',
          onRetry: () => ref.invalidate(productListProvider(_query)),
        );
      }
      return const LoadingView();
    }
    if (list.isEmpty) {
      return Center(
        child: EmptyView(
          message: _query.trim().isEmpty
              ? 'No products yet — tap refresh to pull the catalogue'
              : 'No products match "${_query.trim()}"',
          icon: Icons.inventory_2_outlined,
        ),
      );
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final product = list[index];
        return ListTile(
          key: Key('product-${product.sku}'),
          title: Text(product.name),
          subtitle: Text.rich(
            TextSpan(
              text: '${product.sku} • per ${product.unit} • ',
              children: [
                TextSpan(
                  text: product.stockLabel,
                  style: product.stock == 0
                      ? TextStyle(color: Theme.of(context).colorScheme.error)
                      : null,
                ),
              ],
            ),
          ),
          trailing: Text(
            formatPaisa(product.pricePaisa),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          onTap: () => Navigator.of(context).pop(product),
        );
      },
    );
  }
}
