import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_drawer.dart';
import '../../../app/sync_status_action.dart';
import '../../../core/erp/api_exception.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/logger.dart';
import '../../../core/widgets/state_views.dart';
import '../data/dealer_repository_impl.dart';
import '../domain/dealer.dart';
import 'credit_usage_bar.dart';
import 'dealer_detail_screen.dart';

/// Width at which the dealer list and detail sit side by side.
const double _splitBreakpoint = 900;

/// Dealers matching the search text; a new stream starts when the query changes.
final dealerListProvider = StreamProvider.family<List<Dealer>, String>(
  (ref, query) =>
      ref.watch(dealerRepositoryProvider).watchDealers(query: query),
  isAutoDispose: true,
);

/// Dealer list with search, credit utilisation and pull-to-refresh.
///
/// On screens at least [_splitBreakpoint] wide it also shows the detail of
/// [selectedDealerId] (or a hint) beside the list.
class DealerListScreen extends ConsumerStatefulWidget {
  /// Creates the dealer list screen.
  const DealerListScreen({super.key, this.selectedDealerId});

  /// Dealer shown in the detail pane on wide screens; `null` shows the hint.
  final String? selectedDealerId;

  @override
  ConsumerState<DealerListScreen> createState() => _DealerListScreenState();
}

/// Route entry for `/dealers/:id`: a split view on wide screens, otherwise the
/// plain detail screen pushed on top of the list (today's phone behaviour).
class DealerDetailRoute extends StatelessWidget {
  /// Creates the route widget for [dealerId].
  const DealerDetailRoute({super.key, required this.dealerId});

  /// SAP customer number (`KUNNR`) of the dealer to show.
  final String dealerId;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= _splitBreakpoint
          ? DealerListScreen(selectedDealerId: dealerId)
          : DealerDetailScreen(dealerId: dealerId),
    );
  }
}

class _DealerListScreenState extends ConsumerState<DealerListScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _autoPullStarted = false;
  bool _firstPullDone = false;

  @override
  void initState() {
    super.initState();
    // A fresh install has an empty table, so pull once after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _pullIfEmpty();
      if (mounted) {
        setState(() => _firstPullDone = true);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pullIfEmpty() async {
    if (_autoPullStarted) {
      return;
    }
    _autoPullStarted = true;
    final List<Dealer> dealers;
    try {
      dealers = await ref.read(dealerRepositoryProvider).watchDealers().first;
    } catch (error) {
      // The list body already shows the stream error with a Retry action.
      log('Could not check for dealers before first pull: $error');
      return;
    }
    if (!mounted || dealers.isNotEmpty) {
      return;
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    try {
      final report = await ref.read(syncEngineProvider).syncNow();
      if (!mounted) {
        return;
      }
      final error = report.error;
      if (error == null || report.pulled) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_pullErrorMessage(error))));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_pullErrorMessage(error))));
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
  }

  void _clearSearch() {
    _searchController.clear();
    _onSearchChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final dealers = ref.watch(dealerListProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dealers'),
        actions: const [SyncStatusAction()],
      ),
      drawer: const AppDrawer(),
      body: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < _splitBreakpoint
            ? _buildNarrowBody(dealers)
            : _buildWideBody(dealers),
      ),
    );
  }

  Widget _buildNarrowBody(AsyncValue<List<Dealer>> dealers) {
    return Column(
      children: [
        _buildSearchField(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: _buildBody(dealers, selectInPlace: false),
          ),
        ),
      ],
    );
  }

  /// List and detail side by side; selecting a dealer is a URL change, not a
  /// push, so the detail pane is deep-linkable and survives a refresh.
  Widget _buildWideBody(AsyncValue<List<Dealer>> dealers) {
    final selectedDealerId = widget.selectedDealerId;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 380,
          child: Column(
            children: [
              _buildSearchField(),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: _buildBody(dealers, selectInPlace: true),
                ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: selectedDealerId == null
              ? const Center(
                  child: Text(
                    'Select a dealer',
                    key: Key('dealer-detail-empty'),
                  ),
                )
              : DealerDetailBody(dealerId: selectedDealerId),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        key: const Key('dealer-search'),
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Search by name or area',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.close),
                ),
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  Widget _buildBody(
    AsyncValue<List<Dealer>> dealers, {
    required bool selectInPlace,
  }) {
    final list = dealers.value;
    if (list == null) {
      return _scrollable(
        dealers.hasError
            ? ErrorRetryView(
                message: 'Could not load dealers from this device.',
                onRetry: () => ref.invalidate(dealerListProvider(_query)),
              )
            : const LoadingView(),
      );
    }
    // First login: the dealers are on their way, so do not claim there are none.
    if (list.isEmpty && _query.trim().isEmpty && !_firstPullDone) {
      return _scrollable(const LoadingView());
    }
    if (list.isEmpty) {
      return _scrollable(
        EmptyView(
          message: _query.trim().isEmpty
              ? 'No dealers yet — tap the sync button to load them'
              : 'No dealers match "${_query.trim()}"',
          icon: Icons.storefront_outlined,
        ),
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: list.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final dealer = list[index];
        return ListTile(
          key: Key('dealer-${dealer.dealerId}'),
          title: Text(dealer.name),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(dealer.area ?? 'No area'),
              const SizedBox(height: 8),
              CreditUsageBar(dealer: dealer),
              const SizedBox(height: 4),
            ],
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.chevron_right),
          onTap: () => selectInPlace
              ? context.go('/dealers/${dealer.dealerId}')
              : context.push('/dealers/${dealer.dealerId}'),
        );
      },
    );
  }

  /// Keeps loading and empty states pull-to-refreshable.
  Widget _scrollable(Widget child) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(padding: const EdgeInsets.only(top: 96), child: child),
      ],
    );
  }
}

/// Maps a failed pull to a message; the saved rows stay on screen either way.
String _pullErrorMessage(Object error) {
  return switch (error) {
    NetworkException() => 'Offline — showing saved data',
    ApiTimeoutException() => 'Server timed out — showing saved data',
    ServerException() => 'Server unavailable — showing saved data',
    _ => 'Could not refresh — showing saved data',
  };
}
